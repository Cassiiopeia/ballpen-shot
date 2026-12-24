"""첫 실행 스윙 그림 생성: assets/illustrations/ball_course.webp > 배경(클럽 지움) · 클럽 · 장갑

원본 장면 1장이 단일 원본, 세 층은 이 스크립트로만 만든다 (손으로 고치지 않음)
실행: python3 brand/generate_course_swing_layers.py  (레포 루트 기준)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
ILLUSTRATION_DIR = REPO_ROOT / "assets/illustrations"
SOURCE_PATH = ILLUSTRATION_DIR / "ball_course.webp"

# 클럽·장갑 층을 잘라 내는 영역 (원본 1024x576 화소, 앱 CourseSwingGolfer 의 값과 같아야 함)
LAYER_BOX = (30, 310, 190, 480)
# 클럽(헤드와 자루) 다각형, 장갑 타원·손잡이 끝 다각형
CLUB_POLYGON = [(40, 362), (46, 340), (62, 326), (80, 330), (79, 344), (68, 362),
                (66, 372), (112, 426), (100, 440), (58, 380), (44, 372)]
GLOVE_ELLIPSES = [(89, 407, 129, 447), (118, 426, 155, 461)]
GRIP_POLYGON = [(137, 447), (152, 447), (162, 462), (150, 471), (139, 456)]
# 배경에서 클럽 자리를 덮을 화소: 하늘·언덕은 오른쪽 300, 공과 겹치면 바로 오른쪽 34
SKY_SOURCE_SHIFT = 300
BALL_SOURCE_SHIFT = 34
BALL_CENTER, BALL_RADIUS = (167, 442), 78
# 하늘과 클럽 화소를 가르는 색 차이 합
CLUB_COLOR_THRESHOLD = 40


def draw_masks(size):
    club = Image.new("L", size, 0)
    ImageDraw.Draw(club).polygon(CLUB_POLYGON, fill=255)
    glove = Image.new("L", size, 0)
    glove_draw = ImageDraw.Draw(glove)
    for box in GLOVE_ELLIPSES:
        glove_draw.ellipse(box, fill=255)
    glove_draw.polygon(GRIP_POLYGON, fill=255)
    return club, glove


def erase_club(source, club_mask):
    background = source.copy()
    hole = club_mask.filter(ImageFilter.MaxFilter(7)).load()
    original = source.load()
    pixels = background.load()
    left, top, right, bottom = club_mask.getbbox()
    for y in range(top - 4, bottom + 4):
        for x in range(left - 4, right + 4):
            if not hole[x, y]:
                continue
            is_on_ball = (x - BALL_CENTER[0]) ** 2 + (y - BALL_CENTER[1]) ** 2 < BALL_RADIUS ** 2
            shift = BALL_SOURCE_SHIFT if is_on_ball else SKY_SOURCE_SHIFT
            pixels[x, y] = original[x + shift, y]
    return background


def cut_layer(source, mask, path, background=None):
    alpha = mask.copy()
    if background is not None:  # 클럽: 하늘을 뺀 화소만
        alpha_pixels = alpha.load()
        original, erased = source.load(), background.load()
        for y in range(source.height):
            for x in range(source.width):
                if not alpha_pixels[x, y]:
                    continue
                difference = sum(abs(original[x, y][i] - erased[x, y][i]) for i in range(3))
                alpha_pixels[x, y] = 255 if difference > CLUB_COLOR_THRESHOLD else 0
    layer = source.convert("RGBA")
    layer.putalpha(alpha.filter(ImageFilter.GaussianBlur(0.7)))
    layer.crop(LAYER_BOX).save(path, "WEBP", quality=92)


def main():
    source = Image.open(SOURCE_PATH).convert("RGB")
    club_mask, glove_mask = draw_masks(source.size)
    background = erase_club(source, club_mask)
    background.save(ILLUSTRATION_DIR / "ball_course_background.webp", "WEBP", quality=90)
    cut_layer(source, club_mask, ILLUSTRATION_DIR / "ball_course_club.webp", background)
    cut_layer(source, glove_mask, ILLUSTRATION_DIR / "ball_course_gloves.webp")


if __name__ == "__main__":
    main()
