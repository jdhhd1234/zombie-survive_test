#pragma once

#include "map_data.hpp"

#include <cstdint>
#include <vector>

// 1m 격자에 이미 쓴 자리를 칠해 두고, 새로 놓을 것이 겹치는지 묻는다.
constexpr std::uint8_t TAKEN_ROAD = 1;
constexpr std::uint8_t TAKEN_SOLID = 2;    // 건물과 큰 소품
constexpr std::uint8_t TAKEN_RESERVED = 4; // 구조 지점, 전차 길
constexpr std::uint8_t TAKEN_CREEK = 8;
constexpr std::uint8_t TAKEN_CLOSED = 16;  // 기지처럼 생성기가 건드리지 않는 곳과 격자 밖
constexpr std::uint8_t TAKEN_ANY = 31;

class MapGrid
{
public:
    MapGrid();

    void paintBox(const MapBox& box, std::uint8_t flag);
    void paintRect(const MapRect& rect, std::uint8_t flag);
    void paintDisc(const MapPoint& center, float radius, std::uint8_t flag);
    // 상자를 사방으로 grow만큼 넓힌 자리에 걸친 표시를 모두 합친다.
    std::uint8_t flagsUnder(const MapBox& box, float grow) const;
    std::uint8_t flagsAt(float x, float z) const;

private:
    std::vector<std::uint8_t> cells;
};
