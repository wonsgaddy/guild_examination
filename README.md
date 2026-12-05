# guild_examination
work harder

## Godot 4.7.2

Godot 프로젝트 매니저에서 `project.godot`을 가져오세요. F5로 전체 화면을 실행할 수 있습니다.

- 전체 레이아웃은 `scenes/guild_examination.tscn`의 2D 뷰에서 편집합니다. Rectangle 2~5는 Godot의 Control, Label, Polygon2D 노드로 구성했습니다.
- 책상, 카메라, 임시 의뢰서와 신분증은 `scenes/guild_desk_3d.tscn`의 3D 뷰에서 편집합니다. 이 씬은 전체 화면에 렌더링되며 메인 씬의 `Overlay` CanvasLayer가 Rectangle 2~5를 책상 위에 표시합니다.
- 기준 해상도는 1920×1080이고 영역 사이 간격은 18px입니다. 열의 경계를 맞추기 위해 Rectangle 5는 1086×162로 배치했습니다.

책상 위 문서는 왼쪽 마우스로 잡아 옮길 수 있습니다. 버튼을 놓으면 문서가 책상 위에 내려앉습니다.

Rectangle 5의 초록색 승인 도장이나 빨간색 반려 도장을 클릭해 집을 수 있습니다. 문서 위에서 왼쪽 마우스로 도장을 찍고, 오른쪽 마우스로 돌려놓습니다.
