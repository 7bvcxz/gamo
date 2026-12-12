# CURRENT_STATE — 지금 무엇이 있는가

갱신: 2026-12-12 · Step 01 (설계·감사만)

## 있는 것
- 이 폴더의 설계 문서 7개 + `ARCHITECTURE.md`의 재사용 표.
- 게임 코드·Godot 프로젝트 **없음**. 웹 export 없음(Step 02에서 생김).

## 레퍼런스 에셋 `[누락]`
이슈가 말한 "여섯 장의 제공 이미지와 승인된 기준 레퍼런스"는 `~/Workspace/download`에 없다.

- 확인: 디렉터리 전체 목록(50개 항목), 이름(`corn|quad|autumn|farm|ref`), 12월 이후 수정된 PNG/JPG/WebP 전체 검색(`/` 아래 한 파일시스템). 관련 이미지 없음.
  기존 `momonium_farm.png`(10월), 무관한 `mouv-*`·`cat.png`만 있다. 이름만 보고 옥수수 게임 레퍼런스로 취급하지 않는다.
- 영향: Step 03(규격 보정)·Step 04(구도 비교)·ART_DIRECTION의 모든 수치. 이미지 없이 만든 것은 `placeholder`로 표시하고, 도착하면 Step 03 도구로 다시 보정한다.
- 필요한 사용자 작업: 이미지를 `~/Workspace/download`(또는 알려 준 경로)에 넣기.

## 열린 `[질문]`
VISION.md 목록 6개. 구현 중 답이 필요해지면 그 단계에서 멈추고 묻는다.
