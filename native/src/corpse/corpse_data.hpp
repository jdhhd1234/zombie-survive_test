#pragma once

#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <array>
#include <cstdint>
#include <vector>

// 시체와 초소형 래그돌. 거리는 미터, 시간은 초.

// 래그돌은 질점 여덟 개다. 팔과 다리는 굽지 않는 막대 하나로 본다.
constexpr int DOLL_PELVIS = 0;
constexpr int DOLL_SHOULDER_L = 1;
constexpr int DOLL_SHOULDER_R = 2;
constexpr int DOLL_HEAD = 3;
constexpr int DOLL_HAND_L = 4;
constexpr int DOLL_HAND_R = 5;
constexpr int DOLL_FOOT_L = 6;
constexpr int DOLL_FOOT_R = 7;
constexpr int DOLL_POINTS = 8;
// 뼈대표에만 있고 움직이지는 않는 자리: 다리가 시작하는 곳
constexpr int DOLL_HIP_L = 8;
constexpr int DOLL_HIP_R = 9;
constexpr int DOLL_JOINTS = 10;

// 본이 따라가는 몸의 부분
constexpr int PART_TORSO = 0;
constexpr int PART_HEAD = 1;
constexpr int PART_ARM_L = 2;
constexpr int PART_ARM_R = 3;
constexpr int PART_LEG_L = 4;
constexpr int PART_LEG_R = 5;
constexpr int PART_COUNT = 6;

constexpr float DOLL_STEP = 1.0f / 60.0f;
constexpr int DOLL_ITERATIONS = 4;
constexpr float DOLL_GRAVITY = 9.8f;
constexpr float DOLL_DAMPING = 0.985f;
constexpr float DOLL_FRICTION = 0.55f;    // 땅에 닿은 질점에 한 단계 뒤 남는 수평 속도의 비율
constexpr float DOLL_RADIUS = 0.13f;      // 몸통과 팔다리의 굵기
constexpr float DOLL_ROOM = 0.42f;        // 두 래그돌의 골반이 떨어지려는 거리
constexpr float DOLL_MAX_SPEED = 14.0f;
constexpr float DOLL_REST_SPEED = 0.25f;  // 이보다 느린 채로 DOLL_REST_TIME이 지나면 잠든다
constexpr float DOLL_REST_TIME = 0.6f;

constexpr float PUSH_HEIGHT = 1.3f;       // 차체가 시체를 미는 높이
constexpr float PUSH_REACH = 0.2f;
constexpr float PUSH_SPEED = 0.2f;        // 이보다 느린 유닛은 시체를 깨우지 않는다
constexpr float HEAVY_WIDTH = 1.5f;       // 폭이 이보다 넓으면 차량이다
constexpr float SLIP_CHANCE = 0.25f;      // 차체 앞의 시체가 밀리지 않고 밑으로 깔리는 비율
constexpr float LOAD_DEPTH = 2.6f;        // 차체 앞 이만큼까지의 시체가 차를 막는다
constexpr float LOAD_SIDE = 0.3f;

constexpr int PUSHER_FIELDS = 6;          // x, z, 방향, 폭, 길이, 속도(뒤로 가면 음수)

struct CorpseSlot
{
    bool used = false;
    bool flat = false; // 차에 깔려 납작해졌다. 밀리지도 막지도 않는다
    int row = -1;      // 래그돌이면 그 번호
    int frame = 0;     // 누운 자세로 쓰는 동작 프레임
    godot::Transform3D place;
    godot::Vector3 middle; // 골반의 자리
};

struct Ragdoll
{
    int slot = -1; // 비어 있으면 -1
    bool awake = false;
    float idle = 0.0f;
    float age = 0.0f;
    std::array<godot::Vector3, DOLL_POINTS> points;
    std::array<godot::Vector3, DOLL_POINTS> before;
};

struct DollRig
{
    std::vector<int> parts; // 본마다 PART_*
    std::array<godot::Vector3, DOLL_JOINTS> rest;
    // 프레임마다 DOLL_POINTS개. 누운 자세 그대로 래그돌을 시작하게 한다.
    std::vector<godot::Vector3> poses;
    int firstFrame = 0;
};

// 시체에 부딪히는 유닛 하나의 바닥 상자
struct Pusher
{
    float x = 0.0f;
    float z = 0.0f;
    float sinA = 0.0f; // 앞 방향은 (sinA, cosA)
    float cosA = 1.0f;
    float halfWidth = 0.0f;
    float halfLength = 0.0f;
    float speed = 0.0f;
    bool heavy = false;
};
