#pragma once

#include "crowd_data.hpp"

#include <godot_cpp/variant/packed_float32_array.hpp>

#include <array>
#include <cstdint>
#include <vector>

// 유닛이 재생할 수 있는 동작 자리. 종류마다 이 자리에 실제 클립을 연결한다.
constexpr std::uint8_t POSE_IDLE = 0;
constexpr std::uint8_t POSE_MOVE = 1;
constexpr std::uint8_t POSE_FIRE = 2;
constexpr std::uint8_t POSE_FIRE_MOVE = 3;
constexpr std::uint8_t POSE_RELOAD = 4;
constexpr std::uint8_t POSE_WOUNDED = 5;
constexpr std::uint8_t POSE_WORK = 6;
constexpr std::uint8_t POSE_ATTACK = 7;
constexpr std::uint8_t POSE_SEARCH = 8;
constexpr std::uint8_t POSE_ALERT = 9;
constexpr std::uint8_t POSE_DIVE = 10;
constexpr std::uint8_t POSE_COVER = 11;
constexpr std::uint8_t POSE_COVER_FIRE = 12;
constexpr std::uint8_t POSE_RADIO = 13;
constexpr std::uint8_t POSE_LISTEN = 14;
constexpr std::uint8_t POSE_BANDAGE = 15;
constexpr std::uint8_t POSE_WOUNDED_SIT = 16;
constexpr int POSE_COUNT = 17;

// 클립 표의 한 줄에 들어가는 값의 수: 시작 프레임, 프레임 수, 기준 속도(m/s, 0이면 시간 재생), 반복 여부
constexpr int CLIP_FIELDS = 4;
constexpr float ANIM_FPS = 30.0f;

// 본 행렬 텍스처 안에서 한 동작이 차지하는 구간.
struct UnitClip
{
    float start = 0.0f;
    float count = 0.0f;
    float refSpeed = 0.0f;
    bool loop = true;
};

// 셰이더에 넘길 한 유닛의 프레임: 앞 프레임, 뒤 프레임, 보간 비율.
struct AnimFrame
{
    float frameA = 0.0f;
    float frameB = 0.0f;
    float blend = 0.0f;
};

// 유닛 상태에서 동작을 고르고 재생 위치를 진행한다.
class UnitAnimator
{
public:
    // table은 POSE_COUNT × CLIP_FIELDS 값이다. 프레임 수가 0인 자리는 대기 동작으로 대신한다.
    void setClips(int kind, const godot::PackedFloat32Array& table);
    void advance(CrowdData& crowd, float delta);
    const std::vector<AnimFrame>& getFrames() const;

private:
    std::uint8_t choosePose(const CrowdData& crowd, std::size_t index) const;
    std::uint8_t soldierPose(const CrowdData& crowd, std::size_t index, bool moving) const;
    std::uint8_t coverPose(const CrowdData& crowd, std::size_t index) const;
    bool seesZombie(const CrowdData& crowd, std::size_t index) const;
    std::uint8_t resolve(int kind, std::uint8_t pose, bool moving) const;
    bool hasClip(int kind, std::uint8_t pose) const;
    float startPhase(const CrowdData& crowd, std::size_t index) const;

    std::array<std::array<UnitClip, POSE_COUNT>, UNIT_KIND_COUNT> clips{};
    std::vector<AnimFrame> frames;
};
