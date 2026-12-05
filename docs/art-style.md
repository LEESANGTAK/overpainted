# 그림 스타일 규칙 (초안)

2026-12-05, 디자이너 결정: **그림은 AI로 만들되 강하게 제약한다.** 이 문서는 그 제약이다. 새 그림은 모두 이 규칙으로 만들고, 만든 뒤에는 [tools/paint-pass.py](../tools/paint-pass.py)로 후처리한다.

목표는 "AI가 그린 평균적인 그림"이 아니라 "한 사람(그리는 사람)이 평생 그린 그림"처럼 보이는 것이다. 한 손에서 나온 그림은 색, 선, 빛을 그리는 방식이 같다.

## 1. 팔레트: 고정

그림에 쓰는 색은 아래뿐이다. 후처리가 이 팔레트로 강제로 맞춘다.

| 이름 | 색 | 쓰는 곳 |
|---|---|---|
| 먹 | `#2b2118` | 선, 가장 깊은 그늘 |
| 그늘 | `#5c4b3b` | 그늘진 면 |
| 중간 | `#9a8970` | 나무, 벽의 기본 톤 |
| 빛 | `#d6c8ab` | 빛 받는 면 |
| 종이 | `#efe6d2` | 하이라이트, 하늘의 밝은 부분 |
| 회청 | `#6f7c86` | 창밖, 하늘, 유리에만 |
| **붉은색** | `#9e3f2c` | **숨은 사람의 색. 목도리와 그 사람의 물건에만.** 다른 곳에는 붉은 계열을 쓰지 않는다 |

붉은색 규칙은 이야기에서 왔다([story.md](story.md) "붉은색"). 화면에서 유일하게 색이 있는 것이 숨은 사람의 흔적이 된다. 위험한 시기(3~7장)에는 붉은색이 덧칠 밑에서만 비치므로, 그림 안의 붉은색도 줄인다.

## 2. 선과 디테일

- 먹선 한 종류. 굵기는 같고, 끝이 조금 마른다.
- **해칭은 그늘에만.** 빛 받는 면은 맑은 수채 번짐으로 둔다. AI 그림은 화면 전체에 같은 밀도로 해칭을 넣는데, 이것이 가장 큰 AI 티다.
- **디테일은 한 곳에만 모은다.** 그림마다 초점 하나(이야기 단서가 있는 곳)를 정하고, 가장자리로 갈수록 선이 줄고 번짐만 남게 한다. 후처리가 이 감쇠를 한 번 더 건다.

## 3. 빛

- 기본은 흐린 날의 고른 빛이다. 창으로 쏟아지는 빛줄기(god ray)는 쓰지 않는다.
- 빛줄기는 이야기에서 한 번만 쓴다: 11장 "그 뒤"의 마지막 그림.

## 4. 사람

- 얼굴은 보이지 않는다(story.md). 등을 돌리거나, 창 쪽을 보거나, 그늘에 있다.
- 사람도 다른 사물과 같은 먹선과 번짐으로 그린다. **새까만 실루엣은 쓰지 않는다**(ch3_stairwell이 이 규칙을 어긴다).
- 두 사람의 체형과 옷은 그림마다 같다. 아래 설명을 글자 그대로 붙여 쓴다. 성별 단어는 쓰지 않는다("a person").
  - **그리는 사람**: 나이는 머리색으로만 바뀐다(1장 검정 → 9장 이후 회색).
    `a tall thin person with slightly stooped shoulders, short hair, a work shirt with rolled sleeves, paint on the hands, seen from behind`
  - **숨은 사람**: 옷을 정하지 않으면 모델이 원피스를 그려 성별이 정해져 버린다. 긴 외투와 바지는 8장의 "외투로 위장한 사람"과도 이어진다(2026-12-05).
    `a smaller person with one long braid down the back, a long plain coat over trousers, always wearing the scarf, seen from behind`

## 5. 모티프: 매번 같은 생김새

소품은 이야기의 장치이므로 뺄 수 없다. 대신 **매번 똑같이** 그려서 "아늑한 방의 소품"이 아니라 "그 집의 그 물건"이 되게 한다. 프롬프트에 아래 영어 설명을 글자 그대로 넣는다. 2026-12-05 디자이너가 정했다.

- **목도리** (숨은 사람의 붉은색): 기운 자리가 있는 손뜨개.
  `a chunky hand-knitted wool scarf in muted vermilion, fringe on one end only, one darned patch in paler yarn near the middle`
- **찻잔** (1장): 같은 잔 두 개. 1장에서는 둘이 나란히, 위험한 시기에는 한 잔만 놓인다. 따뜻함은 김이 아니라 숟가락과 반쯤 남은 차로 보인다.
  `two identical handleless white bowl-shaped cups side by side, one with a small chip in the rim, one half full with a spoon resting in it`
- **편지** (5장): 받는 사람 칸이 빈 봉투. 봉인의 붉은색이 숨은 사람의 편지임을 말한다.
  `a folded yellowed envelope, the address lines on its front left blank, sealed with a plain muted-vermilion wax seal`
- **책** (2장): 숨은 사람의 책. 목도리와 같은 붉은 실 한 가닥을 책갈피로 끼웠다.
  `a small cloth-bound book, a length of the same muted-vermilion yarn as the scarf tucked between its pages as a bookmark`
- **집**: 다락이 있는 2층 목조 집. 둥근 아치 창 하나가 여러 그림에 다시 나온다.
  `a two-storey timber house: one tall round-arched window in the main room only (every other window is plain and rectangular), wide plank floors, a narrow steep staircase, an attic under a sloping roof`

**크기**: 모티프는 장면 속에서 실제 크기로 그린다. 잔은 한 손에 들어가고, 목도리 폭은 손바닥 하나 정도이며, 멀리 있는 것은 더 작다. 기준 그림(art/reference/sheet.png)의 소품은 확대한 습작이라, 이 규칙이 없으면 장면에 그 크기가 그대로 옮겨진다(2026-12-05, 마당 그림에서 잔이 사람 머리만 하게 나왔다).

## 6. 쓰지 않는 것

김 나는 찻잔의 김 줄기, 화면을 덮는 담쟁이, 이유 없는 새와 나비, 떠다니는 먼지 빛, 렌즈 플레어, 새까만 실루엣, 금 간 거울처럼 "쓸쓸함"을 대신 말해 주는 장식.

## 7. 프롬프트 틀

```
Ink line and transparent watercolour wash on cream paper, by one hand.
Limited palette: umber ink, warm greys, cream paper; grey-blue only for sky and glass;
[붉은색이 필요할 때만] one muted vermilion accent: <목도리 설명 그대로>.
Hatching only in the shadows; lit surfaces are clean washes. Detail gathered around <초점>,
fading to loose wash toward the edges. Soft overcast light, no light rays.
Scene: <장면>. <사람 설명 그대로>, face not visible.
No steam, no ivy, no birds, no dust motes, no silhouettes.
```

## 8. 받아들이기 전 확인

AI 그림은 오래 들여다보면 구조가 틀린 곳이 보인다. 퍼즐을 푸는 동안 플레이어는 그림을 오래 본다.

- 창살, 들보, 계단 단이 끊기거나 엉뚱한 곳으로 이어지지 않는가
- 의자·탁자 다리 수, 원근이 맞는가
- 모티프가 5의 설명과 같은가
- 6의 금지 목록이 없는가

틀린 곳이 있으면 다시 뽑거나, 그 부분만 다시 그리게 한다(인페인팅). 후처리로 고칠 수 없다.

## 9. 후처리

```
python tools/paint-pass.py <원본.png> <결과.png>
```

원본은 `art/paintings-src/`에 두고, 게임에는 후처리한 결과만 넣는다. 후처리가 하는 일:

1. 밝기를 1의 팔레트 계단으로 다시 칠한다(그림마다 달랐던 색감을 하나로).
2. 붉은 계열만 붉은색 하나로 남기고, 나머지 색은 팔레트로 흡수한다.
3. 초점 밖의 잔 해칭을 누그러뜨린다(가장자리로 갈수록).
4. 같은 종이 결을 모든 그림에 입힌다.

장에 따라 두 값을 바꾼다. AI는 "저녁", "어둡게", "목도리를 숨겨"를 잘 지키지 않아서, 분위기는 후처리로 맞춘다.

| 장 | `--dim` | `--red` |
|---|---|---|
| 1~2 | 0 | 1 |
| 3~7 (위험한 시기) | 0.35 | 0.4 |
| 8 이후 | 정할 것 | 정할 것 |
