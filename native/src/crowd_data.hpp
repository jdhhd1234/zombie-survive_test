#pragma once

#include "ai/agent_data.hpp"

#include <array>
#include <cstdint>
#include <vector>

// 0: 보병, 1: 공병, 2: 좀비, 3: 민간인, 4: 부머, 5: 플라이베트, 6: 페스터
constexpr int UNIT_KIND_COUNT = 7;
constexpr std::uint8_t UNIT_KIND_ENGINEER = 1;
constexpr std::uint8_t UNIT_KIND_ZOMBIE = 2;
constexpr std::uint8_t UNIT_KIND_CIVILIAN = 3;
constexpr std::uint8_t UNIT_KIND_BOOMER = 4;  // 차량으로 달려가 터진다
constexpr std::uint8_t UNIT_KIND_FLYBAT = 5;  // 건물을 넘어 날아온다
constexpr std::uint8_t UNIT_KIND_FESTER = 6;  // 빨리 달린다
constexpr std::array<bool, UNIT_KIND_COUNT> KIND_IS_ZOMBIE = { false, false, true, false, true, true, true };

// 개별 유닛 데이터. 모든 배열에서 같은 인덱스가 같은 유닛이다.
struct CrowdData
{
    std::vector<float> x;
    std::vector<float> z;
    std::vector<float> heading;
    std::vector<float> offsetX; // 무리 중심에서 이 유닛이 설 자리
    std::vector<float> offsetZ;
    std::vector<std::uint8_t> kind;
    std::vector<int> group;

    // 대열 대신 따라갈 지점. moveSpeed가 0보다 크면 대열 위치를 무시한다.
    // 좀비의 추격과 공황에 빠진 병사의 도주에 쓴다.
    std::vector<float> moveX;
    std::vector<float> moveZ;
    std::vector<float> moveSpeed;

    // 화면 표시용. pace는 지난 이동 단계의 실제 속도(m/s), anim*은 재생 중인 동작과 프레임 위치다.
    std::vector<float> pace;
    std::vector<std::uint8_t> animPose;
    std::vector<float> animPhase;

    // 길찾기: 목표가 직선으로 막혀 있을 때만 경로를 만든다. path는 x, z 순서의 거쳐 갈 점이다.
    std::vector<std::vector<float>> path;
    std::vector<int> pathStep;
    std::vector<float> pathGoalX;
    std::vector<float> pathGoalZ;
    std::vector<float> stall; // 가려는데 못 움직인 시간(초)

    // 밀린 뒤 충돌 검사에 깨어 있을 남은 시간(초). 0이면 스스로 움직일 때만 검사한다
    std::vector<float> unsettled;

    std::vector<float> altitude; // 땅에서 뜬 높이(m). 플라이베트만 쓴다

    // 전투와 판단 상태(native/src/ai). 민간인은 hp만 쓴다.
    AgentData agent;
    std::uint32_t nextUid = 1;
};

// 무리 데이터. 무리 번호가 곧 인덱스다.
struct GroupData
{
    std::vector<float> targetX;
    std::vector<float> targetZ;
    std::vector<float> speed;
    std::vector<float> spacing;
    std::vector<std::uint8_t> scatter; // 1이면 대열 없이 흩어져 선다
    std::vector<float> skill;          // 사격 실력 배율. 피로, 사기, 병과를 반영한다
};
