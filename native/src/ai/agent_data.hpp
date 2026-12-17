#pragma once

#include <cstdint>
#include <vector>

// 한 병사가 기억하는 좀비 수
constexpr int MEMORY_SLOTS = 6;

constexpr std::uint32_t NO_UID = 0;

// 유닛별 AI 상태. CrowdData와 같은 인덱스를 쓴다.
// 슬롯이 여러 개인 값은 [유닛 * MEMORY_SLOTS + 슬롯] 위치에 있다.
struct AgentData
{
    // 유닛이 사라져도 다시 쓰이지 않는 번호. 기억과 보고는 인덱스 대신 이 번호로 좀비를 가리킨다.
    std::vector<std::uint32_t> uid;

    // 전투 상태
    std::vector<float> hp;
    std::vector<float> cooldown; // 다음 사격 또는 공격까지 남은 시간
    std::vector<float> reload;   // 재장전이 끝나기까지 남은 시간
    std::vector<int> rounds;     // 탄창에 남은 탄
    std::vector<float> stagger;  // 좀비가 총에 맞고 비틀거리는 남은 시간
    std::vector<std::uint8_t> aggro; // 1이면 병사를 발견한 좀비

    // 병사 상태 머신(SOLDIER_*)과 분대가 맡긴 역할(ROLE_*)
    std::vector<std::uint8_t> state;
    std::vector<std::uint8_t> role;
    std::vector<int> rank; // 기동조 안에서의 순번. 기동조가 설 자리를 정한다

    // 병사마다 다른 성격
    std::vector<float> reaction;   // 처음 본 좀비를 쏠 수 있게 되기까지 걸리는 시간
    std::vector<float> discipline; // 높을수록 절망이 천천히 쌓인다

    // 사기: 절망이 기준을 넘으면 무너져 달아난다
    std::vector<float> despair;
    std::vector<std::uint8_t> broken;

    // 기억하는 좀비. 직접 봤거나 분대 보고로 알고 다시 확인한 위치다.
    std::vector<std::uint32_t> memUid;
    std::vector<float> memX;
    std::vector<float> memZ;
    std::vector<float> memSince;  // 마지막으로 본 뒤 지난 시간. 신뢰도가 여기서 나온다
    std::vector<float> memKnown;  // 처음 본 뒤 지난 시간. 반응시간을 넘겨야 쏠 수 있다
    std::vector<float> memReport; // 분대에 보고한 뒤 지난 시간
    std::vector<std::uint8_t> memVisible; // 이번 단계에 보였는지
};
