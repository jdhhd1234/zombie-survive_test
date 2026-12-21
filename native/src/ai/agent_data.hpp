#pragma once

#include <cstdint>
#include <vector>

// 병사 상태
constexpr std::uint8_t SOLDIER_ADVANCE = 0; // 보이는 좀비가 없다. 대열을 따라간다
constexpr std::uint8_t SOLDIER_FIRE = 1;    // 멈춰서 가장 가까운 좀비를 쏜다
constexpr std::uint8_t SOLDIER_RELOAD = 2;  // 멈춰서 재장전한다

// 유닛별 AI 상태. CrowdData와 같은 인덱스를 쓴다.
struct AgentData
{
    // 유닛이 사라져도 다시 쓰이지 않는 번호
    std::vector<std::uint32_t> uid;

    std::vector<float> hp;
    std::vector<float> cooldown; // 다음 사격 또는 공격까지 남은 시간
    std::vector<float> reload;   // 재장전이 끝나기까지 남은 시간
    std::vector<int> rounds;     // 탄창에 남은 탄
    std::vector<float> stagger;  // 좀비가 총에 맞고 비틀거리는 남은 시간
    std::vector<std::uint8_t> aggro; // 1이면 병사를 발견한 좀비
    std::vector<std::uint8_t> state; // 병사 상태(SOLDIER_*)
};
