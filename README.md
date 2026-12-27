# ZUnion

[English](#english) · [한국어](#한국어)

Play in a desktop browser / 데스크톱 브라우저에서 실행: https://zunion-xi.vercel.app

---

## English

ZUnion is a free prototype of a real-time strategy game. You retake real Texas towns from zombies, zone by zone, and fly the survivors out. It is built with Godot 4.7 and a C++ GDExtension.

### Relationship to Ebbtide and other games

**ZUnion is an independent project. It is not affiliated with, endorsed by, or connected to Ebbtide or its developer ProjectAlive.** It is not a sequel, port, mod, demo or replacement of that game. "Ebbtide" belongs to its owner and is named here only to say where some ideas came from.

What we took as inspiration, from publicly shown material only:

- the play style: zooming between an operations map and street fighting, limited supplies, fire support, helicopter assault and rescue
- the general mood of its interface

What ZUnion does not contain:

- No code, models, textures, sounds, music, maps, text, logo or story from Ebbtide. No game file of Ebbtide was used.

What ZUnion does its own way:

| Topic | ZUnion |
|-------|--------|
| Setting | Alpine, Waco, Killeen-Temple and Kelly Field in Texas, starting from the fictional Fort Brennan |
| Maps | Streets, rails, rivers and building plots converted from OpenStreetMap |
| Hordes | Zombie numbers follow the 2020 census population of each region |
| Goal | Clear every zone, or rescue the living survivors |
| Construction | Engineers and an excavator build helipads, factories, a FOB and shelters on site |

If you want the game that inspired this one, see [Ebbtide on Steam](https://store.steampowered.com/app/4915700/).

Other games we learned from: Infection Free Zone, They Are Billions, XCOM 2, WARNO, Hearts of Iron IV, Frostpunk, Project Zomboid and Defilade. For Defilade we studied how its combat AI is organised and how its animation clips are structured (length, looping). No code, asset or keyframe was copied. ZUnion is not affiliated with any of these games.

### Rights holders

If you believe something here infringes your rights, please open an issue in this repository and name the file or screen. We will review it and fix or remove what infringes.

### Real names

Names such as M1A2, F-16, F-15E, Bradley, Stryker, Fort Cavazos, and the names of towns, schools, churches and businesses are used only to identify real things in a fictional story. They belong to their owners. No military, government body, manufacturer, school, church or business endorses this project. The appearance of U.S. military equipment does not imply endorsement by the U.S. Department of Defense.

### Licenses

The [MIT License](LICENSE) covers the source code, the documents and the assets made for this project. **It does not cover the third-party material below**, which keeps its own terms. Details: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

| Material | License |
|----------|---------|
| Map data `assets/maps/*.json`, © OpenStreetMap contributors | ODbL 1.0 |
| Nanum Gothic font | SIL OFL 1.1 |
| Sound effects, muzzle flash, 14 Meshy community models | CC0 1.0 |
| Godot Engine, godot-cpp | MIT, with bundled third-party licenses |
| F-16, F-15E and engineer vehicle models (Meshy community) | CC0 1.0 under Meshy's terms, page label not yet read |

### AI-assisted content

Much of the code was written with AI coding tools, and many 3D models were generated with Meshy AI. Copyright protection for AI-generated material differs by country.

### Build

Windows, Godot 4.7.2 (standard, not Mono), godot-cpp 10.0.1, Python with SCons. The web build also needs Emscripten 4.0.20.

```powershell
.\build.ps1                 # C++ debug build
.\build.ps1 web -Release    # web build and export to build\web
```

---

## 한국어

ZUnion은 무료로 공개한 실시간 전략 게임 시제품이다. 텍사스의 실제 도시를 좀비에게서 구역 단위로 되찾고 생존자를 헬기로 구한다. Godot 4.7과 C++ GDExtension으로 만든다.

### Ebbtide 및 다른 게임과의 관계

**ZUnion은 독립 프로젝트다. Ebbtide 및 그 개발사 ProjectAlive와 제휴·승인·후원 등 어떤 관계도 없다.** Ebbtide의 후속작, 이식작, 모드, 체험판, 대체품이 아니다. "Ebbtide"라는 이름은 권리자의 것이며, 여기서는 아이디어의 출처를 밝히려고만 적는다.

공개된 자료만 보고 참고한 것:

- 플레이 방식: 작전 지도와 거리 전투를 오가는 확대·축소, 유한한 물자, 화력 지원, 헬기 강습과 구조
- 인터페이스의 전반적인 분위기

ZUnion에 들어 있지 않은 것:

- Ebbtide의 코드, 모델, 텍스처, 소리, 음악, 맵, 글, 로고, 이야기. 그 게임의 파일은 쓰지 않았다.

ZUnion이 따로 만든 것:

| 항목 | ZUnion |
|------|--------|
| 배경 | 텍사스의 앨파인, 웨이코, 킬린-템플, 켈리 필드. 가상의 포트 브래넌 기지에서 시작한다 |
| 맵 | OpenStreetMap의 도로, 철도, 강, 건물 자리를 변환했다 |
| 좀비 수 | 지역마다 2020년 인구조사 인구에 따라 정한다 |
| 목표 | 모든 구역을 소탕하거나, 살아 있는 생존자를 구한다 |
| 건설 | 공병과 포크레인이 현장에서 헬기착륙장, 공장, FOB, 대피소를 짓는다 |

영감을 준 게임은 [Steam의 Ebbtide](https://store.steampowered.com/app/4915700/)에서 볼 수 있다.

그 밖에 참고한 게임: Infection Free Zone, They Are Billions, XCOM 2, WARNO, Hearts of Iron IV, Frostpunk, Project Zomboid, Defilade. Defilade에서는 전투 AI의 짜임새와 애니메이션 클립의 구성(길이, 반복 방식)을 공부했다. 코드, 에셋, 키프레임은 복사하지 않았다. ZUnion은 이 게임들과도 관계가 없다.

### 권리자께

권리를 침해한다고 보는 내용이 있으면 이 저장소에 이슈를 열고 해당 파일이나 화면을 알려 주기 바란다. 검토한 뒤 침해하는 내용은 고치거나 내린다.

### 실제 이름

M1A2, F-16, F-15E, 브래들리, 스트라이커, 포트 카바조스, 그리고 도시·학교·교회·업체의 이름은 허구의 이야기에서 실제 대상을 가리키려고만 쓴다. 이름의 권리는 각 권리자에게 있다. 어떤 군, 정부 기관, 제조사, 학교, 교회, 업체도 이 프로젝트를 승인하거나 후원하지 않았다. 미군 장비가 나온다고 해서 미국 국방부가 승인했다는 뜻은 아니다.

### 라이선스

[MIT 라이선스](LICENSE)는 소스 코드, 문서, 이 프로젝트를 위해 만든 에셋에 적용된다. **아래의 제3자 자료에는 적용되지 않으며** 각자의 조건을 따른다. 자세한 내용: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

| 자료 | 라이선스 |
|------|----------|
| 지도 자료 `assets/maps/*.json`, © OpenStreetMap contributors | ODbL 1.0 |
| 나눔고딕 글꼴 | SIL OFL 1.1 |
| 효과음, 총구 섬광, Meshy 커뮤니티 모델 14개 | CC0 1.0 |
| Godot Engine, godot-cpp | MIT와 포함된 제3자 라이선스 |
| F-16, F-15E, 공병차량 모델 (Meshy 커뮤니티) | Meshy 약관상 CC0 1.0, 글의 표시는 확인 전 |

### AI를 쓴 내용물

코드의 상당 부분은 AI 코딩 도구로 썼고, 3D 모델 다수는 Meshy AI로 생성했다. AI 생성물의 저작권 보호 범위는 나라마다 다르다.

### 빌드

Windows, Godot 4.7.2(일반 버전, Mono 아님), godot-cpp 10.0.1, SCons를 설치한 Python이 필요하다. 웹 빌드에는 Emscripten 4.0.20도 필요하다.

```powershell
.\build.ps1                 # C++ 디버그 빌드
.\build.ps1 web -Release    # 웹 빌드와 build\web 내보내기
```
