"""app_update.json 검사: 형식, 필수 버전이 공개판을 넘지 않는지 (docs/architecture/app-update.md)"""
import json
import re
import sys
import urllib.request

POLICY_PATH = "app_update.json"
VERSION_FILE_PATH = "version.yml"
APP_STORE_LOOKUP_URL = "https://itunes.apple.com/lookup?bundleId=kr.suhsaechan.ballpenShot&country=kr"
VERSION_PATTERN = re.compile(r"\d+(\.\d+){0,3}")


def to_numbers(version):
    """버전 > 비교용 숫자 4자리"""
    numbers = [int(part) for part in version.split(".")]
    return numbers + [0] * (4 - len(numbers))


def read_published_ios_version():
    with urllib.request.urlopen(APP_STORE_LOOKUP_URL, timeout=20) as response:
        return json.load(response)["results"][0]["version"]


def read_released_version_code():
    with open(VERSION_FILE_PATH, encoding="utf-8") as version_file:
        return int(re.search(r"^version_code:\s*(\d+)", version_file.read(), re.M).group(1))


def find_errors(policy):
    errors = []
    minimum_version = policy.get("minimumSupportedVersion")
    if minimum_version is not None:
        if not isinstance(minimum_version, str) or not VERSION_PATTERN.fullmatch(minimum_version):
            errors.append("minimumSupportedVersion: null 또는 버전 글자")
        else:
            published = read_published_ios_version()
            if to_numbers(minimum_version) > to_numbers(published):
                errors.append(f"minimumSupportedVersion {minimum_version} > App Store 공개판 {published}")
    minimum_code = policy.get("minimumSupportedAndroidVersionCode")
    if minimum_code is not None:
        released = read_released_version_code()
        if type(minimum_code) is not int or not 0 < minimum_code <= released:
            errors.append(f"minimumSupportedAndroidVersionCode: null 또는 1~{released}")
    if not isinstance(policy.get("headlines", {}), dict):
        errors.append("headlines: 객체")
    return errors


def main():
    with open(POLICY_PATH, encoding="utf-8") as policy_file:
        policy = json.load(policy_file)
    errors = find_errors(policy) if isinstance(policy, dict) else ["최상위: 객체"]
    for error in errors:
        print(f"::error file={POLICY_PATH}::{error}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
