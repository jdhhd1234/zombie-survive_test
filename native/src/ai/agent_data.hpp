#pragma once

#include <cstdint>
#include <vector>

// 병사 상태
constexpr std::uint8_t SOLDIER_ADVANCE = 0; // 보이는 좀비가 없다. 대열을 따라간다
constexpr std::uint8_t SOLDIER_FIRE = 1;    // 가장 가까운 좀비를 쏜다. 이동 명령 중이면 걸으면서 쏜다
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
    std::vector<float> order;    // 0보다 크면 플레이어의 이동 명령을 따르는 중이다. 막혀서 못 가면 줄어든다
    std::vector<float> stagger;  // 좀비가 총에 맞고 비틀거리는 남은 시간
    std::vector<std::uint8_t> aggro; // 1이면 병사를 발견한 좀비
    std::vector<std::uint8_t> state; // 병사 상태(SOLDIER_*)

    // 좀비 군집(HordeSignals): 보거나 듣거나 전해 받은 병사 위치(대략)
    std::vector<float> leadX;
    std::vector<float> leadZ;
    std::vector<float> leadTime;            // 이 정보를 믿고 따라갈 남은 시간. 0이면 정보 없음
    std::vector<std::uint8_t> leadHops;     // 직접 보거나 들었으면 0, 전해 들을 때마다 1씩 는다
    std::vector<float> shoutTimer;          // 다시 울부짖을 수 있을 때까지 남은 시간
};
