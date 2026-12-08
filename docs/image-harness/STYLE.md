# 볼핀샷 art guide

두 가지 그림체: 앱 아이콘(평면 벡터), 앱 안 캐릭터(말랑한 3D). 섞지 않는다.

## 앱 아이콘
- Medium and style: flat vector, modern, minimal, no clutter
- Line and shading: smooth solid shapes, no outlines, no gradients inside the ball
- Palette: deep dark navy background (#0B1220), white ball, one accent trail in vivid lime-green (#B6F23C)
- Lighting: none, flat
- One central symbol: a golf ball with a flowing flight-trail line, readable at 48 px, 10% padding, full-bleed square
- Never: photo-real or 3D, drop shadows, tiny details

## 앱 안 캐릭터 (`characters/ball.md`)
- Medium and style: soft 3D vinyl-toy render, rounded chunky forms, smooth matte surface, no outlines
- Palette: the character is lime green (#B6F23C), props are white or light grey with at most one lime accent
- Lighting: one soft key light from the upper left, gentle fill, subtle rim light, no ground, no cast shadow
- Camera: front three-quarter, very slightly from above, long lens (almost no distortion), same on every image
- Output: transparent background, subject centered, fills about 80% of the square, readable on pure black
- One character per image. 캐릭터는 빈 상태·시트 머리·완료·실패 자리에만 쓰고 목록 줄과 버튼에는 쓰지 않는다

## 앱 안 장면 (설정의 선 미리보기 `assets/illustrations/ball_course.webp`)
- 캐릭터와 같은 말랑한 3D, 조명 동일. 불투명 16:9, 1024x576 WebP
- 해 진 골프장: 남색(#0B1220) 빈 하늘, 낮은 지평선, 어두운 초록 언덕. 선이 그려지는 하늘에는 아무것도 두지 않는다
- 골퍼 마스코트는 왼쪽 아래(폭 9~24%), 깃발은 오른쪽(폭 약 87%)

## Never
- Text, letters, numbers, logos, watermarks, signatures, frames
- Drawing with code (SVG, PIL, canvas). Images come from the image model only
