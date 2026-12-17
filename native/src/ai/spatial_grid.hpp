#pragma once

#include "crowd_data.hpp"

// 유닛을 격자 칸에 나눠 담아 주변 유닛을 빠르게 찾는다. 매 전투 단계마다 다시 만든다.
class SpatialGrid
{
public:
    // include[i]가 0이 아닌 유닛만 담는다.
    void build(const CrowdData& crowd, const std::vector<std::uint8_t>& include, float size);

    // 반지름이 걸치는 칸의 유닛을 out에 담는다. 실제 거리는 호출한 쪽에서 확인한다.
    void query(float x, float z, float radius, std::vector<int>& out) const;

private:
    int clampColumn(float x) const;
    int clampRow(float z) const;

    float cellSize = 8.0f;
    float minX = 0.0f;
    float minZ = 0.0f;
    int columns = 0;
    int rows = 0;
    std::vector<int> cellStart; // 칸 i의 유닛은 items[cellStart[i]]부터 items[cellStart[i + 1]] 앞까지
    std::vector<int> items;
    std::vector<int> cellOfItem;
};
