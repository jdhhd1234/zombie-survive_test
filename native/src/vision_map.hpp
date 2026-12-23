#pragma once

#include "crowd_data.hpp"
#include "map_area.hpp"

#include <cstdint>
#include <vector>

// 시야 격자
constexpr int VISION_CELL = 8;
constexpr float VISION_ORIGIN_X = static_cast<float>(MAP_ORIGIN_X);
constexpr float VISION_ORIGIN_Z = static_cast<float>(MAP_ORIGIN_Z);
constexpr int VISION_WIDTH = MAP_SIZE_X / VISION_CELL;
constexpr int VISION_HEIGHT = MAP_SIZE_Z / VISION_CELL;
constexpr float SOLDIER_SIGHT = 80.0f; // 병사 사거리(FIRE_RANGE)보다 길어야 안 보이는 좀비를 쏘지 않는다

// 병사가 아닌 관측자(전차, 헬기, 기지)
struct Spotter
{
    float x = 0.0f;
    float z = 0.0f;
    float radius = 0.0f;
};

// 아군이 지금 보고 있는 칸을 기록한다. 보이지 않는 좀비는 그리지 않고 작전 지도에도 넘기지 않는다.
class VisionMap
{
public:
    void update(const CrowdData& crowd, const std::vector<Spotter>& spotters);
    // update를 한 번도 부르지 않았으면 모든 곳이 보이는 것으로 본다.
    bool isSeen(float x, float z) const;
    // 보이는 칸은 255, 아니면 0. 행은 z, 열은 x다.
    const std::vector<std::uint8_t>& getCells() const;
    // 칸마다 보이는 좀비 수
    void countZombies(const CrowdData& crowd, std::vector<std::uint8_t>& counts) const;

private:
    int findCell(float x, float z) const;
    void mark(float x, float z, float radius);

    std::vector<std::uint8_t> cells;
};
