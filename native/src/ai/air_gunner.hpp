#pragma once

#include "crowd_data.hpp"

constexpr float CLUSTER_CELL = 7.0f; // 표적을 세는 격자 한 칸. 로켓 한 발이 쓸어버리는 폭쯤

// 공격 헬기가 이번 단계에 겨눌 곳. 값이 없으면 nearestGap이 음수, clusterCount가 0이다.
struct AirTargets
{
    float nearestX = 0.0f; // 기관포: 가장 가까운 좀비
    float nearestZ = 0.0f;
    float nearestGap = -1.0f;
    float clusterX = 0.0f; // 로켓: 가장 빽빽이 모인 곳의 가운데
    float clusterZ = 0.0f;
    int clusterCount = 0;
};

// 스스로 싸우는 공격 헬기의 표적 판단. 기수에서 arc(라디안) 안, range(m) 안의 좀비만 본다.
class AirGunner
{
public:
    AirTargets pick(const CrowdData& crowd, float x, float z, float heading, float arc, float range);

private:
    std::vector<int> counts; // 헬기를 둘러싼 격자 칸마다 좀비 수
    std::vector<float> sumX;
    std::vector<float> sumZ;
};
