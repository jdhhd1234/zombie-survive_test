#pragma once

#include <cstdint>
#include <vector>

// 0: 보병, 1: 공병, 2: 좀비, 3: 민간인
constexpr int UNIT_KIND_COUNT = 4;
constexpr std::uint8_t UNIT_KIND_ENGINEER = 1;
constexpr std::uint8_t UNIT_KIND_ZOMBIE = 2;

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

    // 전투 상태. 민간인은 쓰지 않는다.
    std::vector<float> hp;
    std::vector<float> cooldown; // 다음 사격 또는 공격까지 남은 시간
    std::vector<float> reload;   // 재장전이 끝나기까지 남은 시간
    std::vector<int> rounds;     // 탄창에 남은 탄
    std::vector<float> stress;   // 병사의 공포. 공황 기준을 넘으면 도망친다
    std::vector<float> stagger;  // 좀비가 총에 맞고 비틀거리는 남은 시간
    std::vector<std::uint8_t> panic;
    std::vector<std::uint8_t> aggro; // 1이면 병사를 발견한 좀비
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
