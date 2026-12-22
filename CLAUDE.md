# 코드작성규칙

# Modern C++ 작성규칙(필수로 읽기)

- 스마트 포인터는 진짜 필요할때만 쓰고 가급적 사용하지 않는다.
- std::vector을 가능한 활용한다.
- C언어에 쓰이는 malloc, free, gets_s, scanf같은 문법을 절떄 쓰지 않는다.
- class를 쓸떄는 상속 기반 다형성, 과도한 객체지향 계층 구조, 불필요한 추상화 같은 과도한 OOP요소를 금지하며 오직 class는
의미를 명확히 하기위한 용도로만 사용이 가능하다. .cpp 파일에서는 새로운 class 및 struct의 정의를 원칙적으로 금지한다. 자료형의 정의는 .hpp에 작성하고 .cpp에서는 해당 자료형을 사용하거나 멤버 함수를 구현한다.

- 하나의 class가 비대하게 커지는 God class를 절떄금지한다. 
- RAII와 Move Semantics의 사용을 허락한다.
- operator는 가능한 사용하지 않는다.
- 삼항연산자(`조건 ? a : b`)는 절대 사용하지 않는다. 값을 조건에 따라 고를 때는 기본값을 먼저 정하고 if문으로 바꾼다.
- 프로젝트에서 직접 정의하는 struct는 데이터 보관 용도로만 사용하며, 멤버 함수는 정의하지 않는다. 기능 구현은 class의 멤버 함수에서 담당한다.
- 함수는 반드시 class의 멤버 함수로 작성한다. 전역 함수, namespace에만 속한 함수, .cpp 파일의 static 함수를 금지한다. 내부에서만 쓰는 보조 함수는 private 멤버 함수로 만든다. 단, `main()`이나 GDExtension 진입점 및 등록 함수처럼 외부에서 일반 함수 형태를 요구하는 경우는 예외로 한다.

```cpp
// 금지: class 밖의 함수
void selectLods(const std::array<LodRule, LOD_COUNT>& rules, UnitLodData& units, std::vector<int>& order);

// 허용: class의 멤버 함수
class LodSelector
{
public:
    void selectLods(const std::array<LodRule, LOD_COUNT>& rules, UnitLodData& units);

private:
    std::vector<int> order;
};
```

예제코드(이걸 배껴쓰는게 아니라 이런 스타일로 작성하라는뜻. 여기서 있는 기술적문제까지 배끼라는건 절떄아님.)
```cpp basic_loop.cpp
#include "basic/basic_loop.hpp"
#include "system_3d/system3D.hpp"
#include "PCG_System/assetLoader/asset_loader.hpp"
#include "PCG_System/assetLoader/fbx_loader.hpp"

#include <raylib.h>
#include <iostream>

void MainLoop::mainDraw()
{
    DisableCursor();
    
    SetTargetFPS(60);

    // setting is here
    ModelLoaderAuto loaderAuto;

    /*
    loaderAuto.InitalizeAsset(
        "C:/Users/kym10/Documents/VSCodeProj/PCGEngine/src/asset_test/castle.obj",
        "C:/Users/kym10/Documents/VSCodeProj/PCGEngine/src/asset_test/castle_diffuse.png"
    );
    */

    FBXLoader fbx_loader(
        "C:/Users/kym10/Documents/VSCodeProj/PCGEngine/src/asset_test/fbx_test/Fanal_Laurisilva_Tree_dtre_Raw/Fanal_Laurisilva_Tree_dtre_Raw.fbx"
    );

    // Camera3D
    Camera3D camsetting = basic3d.Basic3DCamSetting();

    // Main game loop
    while (!WindowShouldClose())    // Detect window close button or ESC key
    {
        // Update
        //----------------------------------------------------------------------------------
        UpdateCamera(&camsetting, CAMERA_FREE);
        // TODO: Update your variables here
        //----------------------------------------------------------------------------------

        // Draw
        //----------------------------------------------------------------------------------
        BeginDrawing();

            ClearBackground(RAYWHITE);

            basic3d.Draw3DStartEnd(camsetting, loaderAuto, fbx_loader);

            // [FOR DEBUG] std::cout << camsetting.position.x << camsetting.position.y << camsetting.position.z;

        EndDrawing();
        //----------------------------------------------------------------------------------
    }

    // loaderAuto.DisalbeAsset();
}
```

```hpp basic_loop.hpp
#pragma once
#include "system_3d/system3D.hpp"

class MainLoop
{
public:
    void mainDraw();

private:
    Basic3D basic3d;
};
```

```hpp basic_window.hpp
#pragma once
#include <raylib.h>

class BasicWindow
{
public:

    BasicWindow(const int screenWidth, const int screenHeight)
    {
        InitWindow(screenWidth, screenHeight, "Basic PCG");
    }

    ~BasicWindow()
    {
        CloseWindow();
    }

    // 복사 금지
    BasicWindow(const BasicWindow&) = delete;
    BasicWindow& operator=(const BasicWindow&) = delete;

    // 이동 금지
    BasicWindow(BasicWindow&&) = delete;
    BasicWindow& operator=(BasicWindow&&) = delete;
};
```

```cpp system3D.cpp
#include "system_3d/system3D.hpp"
#include "./PCG_System/assetLoader/asset_loader.hpp"
#include "./PCG_System/assetLoader/fbx_loader.hpp"

#include <raylib.h>
#include <raymath.h>

void Basic3D::Draw3DStartEnd(Camera3D camera, ModelLoaderAuto& loaderAuto, FBXLoader& fbx_loader)
{
    Material defaultMaterial = LoadMaterialDefault();
    defaultMaterial.maps[MATERIAL_MAP_DIFFUSE].color = RED; // 붉은색 큐브

    Matrix rotation = MatrixRotateY((float)GetTime());
    Matrix translation = MatrixTranslate(0.0f, 0.0f, 0.0f);
    Matrix transform = MatrixMultiply(rotation, translation);

    BeginMode3D(camera);
    
        // loaderAuto.DrawAsset({0.0f, 0.0f, 0.0f}, 1.0f, WHITE);
        DrawMesh(fbx_loader.CreateFBX(), defaultMaterial, transform);
        DrawGrid(1000, 10.0f);

    EndMode3D();
}

Camera3D Basic3D::Basic3DCamSetting()
{
    // Define the camera to look into our 3d world
    Camera3D camera = { 0 };
    camera.position = Vector3{ 10.0f, 10.0f, 10.0f }; // Camera position
    camera.target = Vector3{ 0.0f, 0.0f, 0.0f };      // Camera looking at point
    camera.up = Vector3{ 0.0f, 1.0f, 0.0f };          // Camera up vector (rotation towards target)
    camera.fovy = 45.0f;                                // Camera field-of-view Y
    camera.projection = CAMERA_PERSPECTIVE;             // Camera projection type

    return camera;
}
```

```hpp system3D.hpp
#pragma once

struct Camera3D;

class ModelLoaderAuto;
class FBXLoader;

// 기초적 3D 동작을 하는 클래스.
class Basic3D
{
public:
    // 이 함수는 기초3D화면에 관한 세팅을 하는 함수입니다. 
    Camera3D Basic3DCamSetting();

    // 이 함수는 mainLoop에서 3D를 그려주는걸 선언해주는 함수 입니다.
    void Draw3DStartEnd(Camera3D camera, ModelLoaderAuto& loaderAuto, FBXLoader& fbx_loader);
};
```

# GDScript작성규칙

- GDScript는 파이썬과 매우 유사하므로 파이썬 기준으로 말하겠음

핵심은 PEP 8을 매우 엄격히 지키는것.

- 삼항연산자에 해당하는 조건식(`a if 조건 else b`)은 절대 사용하지 않는다. if문으로 쓴다.

# 폴더 규칙

- 게임 AI의 연산, 논리, 추론(병사와 좀비의 판단, 주변 파악, 전투 판정 등)은 `native/src/ai/`에 둔다. AI가 아닌 코드(이동, 렌더링, LOD, GDScript 연결)는 `native/src/`에 둔다.

# C++ / GDScript 역할 분담

- C++(`native/src/`)는 코어만 맡는다: 엔티티(유닛) 처리와 이동, AI, 전투 판정, LOD, 컬링, 대량 유닛의 애니메이션·렌더 버퍼 계산처럼 유닛 수에 비례해 매 프레임 도는 무거운 연산.
- GDScript(`scripts/`)는 표현과 관리를 맡는다: SFX, VFX, 에셋 로딩·관리, UI/HUD와 효과 UI, 카메라, 월드 배치, 게임 규칙 흐름.
- C++는 화면 효과에 필요한 "사건 데이터"(예: 사격 위치, 명중 여부)만 넘기고, 그 데이터로 소리와 이펙트를 내는 일은 GDScript가 한다. C++에서 AudioStream, 파티클, Control 같은 표현용 노드를 다루지 않는다.

# Herdr과 Codex파트너 사용법

- Codex는 에셋을 만들어주는 도우미이다.

$game-asset-pipeline 라는 스킬과 에셋의 기술적 디자인적 상세명령을 입력해서 만들어줄수 있어 Codex가.

