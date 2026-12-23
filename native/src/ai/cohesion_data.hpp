#pragma once

#include <cstdint>
#include <vector>

// 팀 이동 판단 결과. CrowdData와 같은 인덱스를 쓰며 매 이동 단계마다 다시 계산한다.
struct CohesionData
{
    std::vector<float> laneX; // 팀 목표 중심에서 내 자리까지. 모퉁이를 돌 때도 이만큼 떨어져 지난다
    std::vector<float> laneZ;
    std::vector<float> pushX; // 겹친 동료에게서 비켜나는 방향(길이 0~1)
    std::vector<float> pushZ;
    std::vector<float> paceScale; // 동료보다 앞서면 1보다 작다
    std::vector<std::uint8_t> sharedGoal; // 1이면 설 자리가 동료와 겹친다(건물 안을 목표로 받았을 때 등)
};
