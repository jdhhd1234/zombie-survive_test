#pragma once

#include "map_data.hpp"

#include <cstdint>

// 어느 컴파일러에서나 같은 순서로 나오는 난수와 부드러운 잡음.
// 표준 라이브러리의 분포는 컴파일러마다 달라 웹과 Windows의 맵이 달라진다.
class MapRandom
{
public:
    explicit MapRandom(std::uint64_t seed);

    float uniform(); // 0 이상 1 미만
    float range(float low, float high);
    int index(int count); // 0 이상 count 미만
    bool chance(float probability);
    int pick(const MapChoices& choices); // 가중치에 비례해 고른 모델

private:
    std::uint64_t state;
};

class MapNoise
{
public:
    explicit MapNoise(std::uint32_t seed);

    // 0~1. length는 무늬 하나의 크기(m)이다.
    float smooth(float x, float z, float length) const;
    // 크고 작은 무늬를 섞은 잡음
    float layered(float x, float z, float length) const;

private:
    float corner(int x, int z) const;

    std::uint32_t seed;
};
