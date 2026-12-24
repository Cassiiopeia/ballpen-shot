"""앱 아이콘 생성: brand/app_icon_master.png > iOS AppIcon, Android mipmap, 웹 아이콘, Play 스토어 아이콘

마스터 1장(1024x1024, 알파 없음)이 단일 원본, 플랫폼별 파일은 이 스크립트로만 만든다 (손으로 고치지 않음)
실행: python3 brand/generate_platform_assets.py  (레포 루트 기준)
"""
import json
import re
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
MASTER_ICON_PATH = REPO_ROOT / "brand" / "app_icon_master.png"

IOS_ICON_DIR = REPO_ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
ANDROID_RES_DIR = REPO_ROOT / "android/app/src/main/res"
WEB_DIR = REPO_ROOT / "web"
PLAY_STORE_ICON_PATH = REPO_ROOT / "brand" / "play_store_icon_512.png"
# 구매 화면 비교표 머리 등 앱 안에서 쓰는 사본 (pubspec assets)
IN_APP_ICON_PATH = REPO_ROOT / "assets/brand/app_icon.png"
IN_APP_ICON_SIZE_PIXELS = 128

# mipmap 폴더별 런처 아이콘 한 변 크기(px)
ANDROID_LAUNCHER_SIZE_PIXELS_BY_DENSITY = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}
WEB_ICON_SIZE_PIXELS_BY_FILE_NAME = {
    "icons/Icon-192.png": 192,
    "icons/Icon-512.png": 512,
    "icons/Icon-maskable-192.png": 192,  # 마스크 안전 영역: 마스터의 콘텐츠 여백(약 12%)이 이미 확보됨
    "icons/Icon-maskable-512.png": 512,
    "favicon.png": 32,
}
PLAY_STORE_ICON_SIZE_PIXELS = 512


def load_master_icon() -> Image.Image:
    master_icon = Image.open(MASTER_ICON_PATH)
    if master_icon.size != (1024, 1024):
        raise SystemExit(f"마스터 크기가 1024x1024가 아님: {master_icon.size}")
    # iOS는 알파 채널이 있으면 심사에서 거부 > 항상 RGB로 저장
    return master_icon.convert("RGB")


def save_resized(master_icon: Image.Image, target_path: Path, size_pixels: int) -> None:
    target_path.parent.mkdir(parents=True, exist_ok=True)
    master_icon.resize((size_pixels, size_pixels), Image.LANCZOS).save(target_path, format="PNG", optimize=True)


def parse_ios_icon_size_pixels(image_entry: dict) -> int:
    # Contents.json 항목: size "83.5x83.5", scale "2x" > 167
    base_points = float(re.match(r"([\d.]+)x", image_entry["size"]).group(1))
    scale = int(image_entry["scale"].rstrip("x"))
    return round(base_points * scale)


def generate_ios_icons(master_icon: Image.Image) -> int:
    contents = json.loads((IOS_ICON_DIR / "Contents.json").read_text(encoding="utf-8"))
    generated_count = 0
    for image_entry in contents["images"]:
        if "filename" not in image_entry:
            continue
        save_resized(master_icon, IOS_ICON_DIR / image_entry["filename"], parse_ios_icon_size_pixels(image_entry))
        generated_count += 1
    return generated_count


def generate_android_icons(master_icon: Image.Image) -> int:
    for density, size_pixels in ANDROID_LAUNCHER_SIZE_PIXELS_BY_DENSITY.items():
        save_resized(master_icon, ANDROID_RES_DIR / f"mipmap-{density}" / "ic_launcher.png", size_pixels)
    return len(ANDROID_LAUNCHER_SIZE_PIXELS_BY_DENSITY)


def generate_web_icons(master_icon: Image.Image) -> int:
    for relative_path, size_pixels in WEB_ICON_SIZE_PIXELS_BY_FILE_NAME.items():
        save_resized(master_icon, WEB_DIR / relative_path, size_pixels)
    return len(WEB_ICON_SIZE_PIXELS_BY_FILE_NAME)


def main() -> None:
    master_icon = load_master_icon()
    ios_count = generate_ios_icons(master_icon)
    android_count = generate_android_icons(master_icon)
    web_count = generate_web_icons(master_icon)
    save_resized(master_icon, PLAY_STORE_ICON_PATH, PLAY_STORE_ICON_SIZE_PIXELS)
    save_resized(master_icon, IN_APP_ICON_PATH, IN_APP_ICON_SIZE_PIXELS)
    print(f"iOS {ios_count}개, Android {android_count}개, 웹 {web_count}개, Play 스토어 1개, 앱 안 1개 생성")


if __name__ == "__main__":
    main()
