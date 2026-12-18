#pragma once

#include <cstdint>
#include <vector>

// 길찾기 격자. 작전 지역 전체(-160~600, -200~200)를 덮는다.
constexpr float NAV_CELL = 2.0f;
constexpr float NAV_ORIGIN_X = -160.0f;
constexpr float NAV_ORIGIN_Z = -200.0f;
constexpr int NAV_WIDTH = 380;
constexpr int NAV_HEIGHT = 200;
constexpr float UNIT_RADIUS = 0.4f;
// 격자 칸 중심만 검사하므로 칸 대각선 절반만큼 더 부풀려야 얇은 벽을 놓치지 않는다.
constexpr float NAV_INFLATE = UNIT_RADIUS + NAV_CELL * 0.7072f;
constexpr float COVER_STEP = 2.0f;    // 엄폐물 가장자리를 따라 엄폐 지점을 두는 간격
constexpr float COVER_OFFSET = 0.7f;  // 엄폐 지점이 가장자리에서 떨어진 거리
constexpr float COVER_BUCKET = 8.0f;

// 회전한 직사각형 장애물. 회전은 Godot의 Y축 회전과 같다.
struct NavObstacle
{
    float x = 0.0f;
    float z = 0.0f;
    float halfX = 0.0f;
    float halfZ = 0.0f;
    float cosA = 1.0f;
    float sinA = 0.0f;
};

// 몸을 숨길 수 있는 자리. normal은 엄폐물 바깥쪽(숨은 병사의 등 쪽)을 향한다.
struct CoverPoint
{
    float x = 0.0f;
    float z = 0.0f;
    float normalX = 0.0f;
    float normalZ = 0.0f;
    bool valid = true;
};

// A* 탐색용 임시 값. 탐색마다 stamp를 바꿔 배열을 지우지 않고 다시 쓴다.
struct NavSearch
{
    std::vector<float> cost;
    std::vector<int> parent;
    std::vector<std::uint32_t> seen;
    std::vector<std::uint32_t> closed;
    std::uint32_t stamp = 0;
    std::vector<int> cells;
};
