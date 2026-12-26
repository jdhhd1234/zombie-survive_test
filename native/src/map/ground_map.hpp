#pragma once

#include "canvas_area.hpp"
#include "map_data.hpp"
#include "map_random.hpp"
#include "map_warp.hpp"

#include <cstdint>
#include <vector>

// 바닥 그림의 한 칸(m)
constexpr int GROUND_CELL = 2;
constexpr int GROUND_WIDTH = CANVAS_SIZE_X / GROUND_CELL;
constexpr int GROUND_HEIGHT = CANVAS_SIZE_Z / GROUND_CELL;

// 땅의 종류를 칠한 그림. 용도도 같은 격자에 적어 식생이 읽는다.
class GroundMap
{
public:
    GroundMap();

    void paintWild(const MapNoise& noise);
    void paintBlock(const MapBlock& block, const MapWarp& warp, const UseRule& rule);
    // 칸의 경계가 계단으로 보이지 않게 잡음으로 흔들어 칠한다.
    void paintUses(const MapUseGrid& grid, const MapRules& rules, const MapNoise& noise);
    // 물속은 흙바닥, 물가는 무성하게 칠한다.
    void paintWater(const std::vector<MapPoint>& shore);
    void paintCreek(const std::vector<MapPoint>& creek);
    void paintConcrete(const MapBox& box);

    int useAt(float x, float z) const;
    // 칸마다 콘크리트, 흙, 무성함(각 0~255)
    const std::vector<std::uint8_t>& getPixels() const;

private:
    int cellAt(float x, float z) const;
    void raise(int cell, int channel, float value);

    std::vector<std::uint8_t> pixels;
    std::vector<std::uint8_t> uses;
};
