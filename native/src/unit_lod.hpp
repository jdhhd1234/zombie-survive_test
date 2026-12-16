#pragma once

#include <array>
#include <cstdint>
#include <vector>

constexpr int LOD_COUNT = 5;
constexpr std::uint8_t LOD_HIDDEN = 255;

struct LodRule
{
    float minPixels;
    int capacity;
};

struct UnitLodData
{
    std::vector<float> screenPixels; // 화면 밖이면 0
    std::vector<std::uint8_t> lod;   // 이전 프레임 값을 읽고 새 값으로 덮어쓴다
};

class LodSelector
{
public:
    void selectLods(const std::array<LodRule, LOD_COUNT>& rules, UnitLodData& units);

private:
    int findWantedLod(const std::array<LodRule, LOD_COUNT>& rules, float pixels, int previousLod) const;

    std::vector<int> order; // 매 프레임 재할당하지 않도록 보관한다
};
