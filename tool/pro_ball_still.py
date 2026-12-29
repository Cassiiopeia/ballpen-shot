"""PRO 장면의 공 한 장: 각인 없는 옆빛 공, 원 밖은 투명

만드는 법 (venv·글꼴 준비는 update_ball_scene.py 와 같음, 같은 폴더에서)
  python pro_ball_still.py pro_ball.webp
  > assets/illustrations/pro_ball.webp 로 복사
"""

import sys

import bpy  # noqa: F401  (update_ball_scene 이 씀)
from PIL import Image, ImageDraw

import update_ball_scene as ball_scene

SWEEP_PROGRESS = 0.62  # 옆빛이 되는 지점
RENDER_SIZE = 600
# 렌더 안에서 공의 원 (중심 x, y, 반지름 px)
BALL_CIRCLE = (299.8, 313.0, 196.0)
OUTPUT_SIZE = 392


def main():
    ball_scene.PRINT_WIDTH = 0.001  # 각인 없음
    scene, ball, lights = ball_scene.build_scene(RENDER_SIZE, RENDER_SIZE, 128)
    ball_scene.pose(ball, lights, SWEEP_PROGRESS)
    scene.render.filepath = "pro_ball_full.png"
    bpy.ops.render.render(write_still=True)

    center_x, center_y, radius = BALL_CIRCLE
    edges = [center_x - radius, center_y - radius, center_x + radius, center_y + radius]
    # 4배로 그려 줄여 가장자리를 부드럽게
    mask = Image.new("L", (RENDER_SIZE * 4, RENDER_SIZE * 4), 0)
    ImageDraw.Draw(mask).ellipse([value * 4 for value in edges], fill=255)
    image = Image.open("pro_ball_full.png").convert("RGBA")
    image.putalpha(mask.resize((RENDER_SIZE, RENDER_SIZE), Image.LANCZOS))
    box = (int(edges[0]), int(edges[1]), int(edges[2]) + 1, int(edges[3]) + 1)
    image.crop(box).resize((OUTPUT_SIZE, OUTPUT_SIZE), Image.LANCZOS).save(
        sys.argv[1], quality=90, method=6
    )


if __name__ == "__main__":
    main()
