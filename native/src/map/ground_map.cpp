#include "ground_map.hpp"

#include <algorithm>
#include <cmath>

constexpr int CONCRETE = 0;
constexpr int DIRT = 1;
constexpr int LUSH = 2;
constexpr int CHANNELS = 3;
constexpr float CREEK_BED = 7.0f;
constexpr float CREEK_BANK = 24.0f;

GroundMap::GroundMap()
    : pixels(static_cast<std::size_t>(GROUND_WIDTH) * GROUND_HEIGHT * CHANNELS, 0),
      uses(static_cast<std::size_t>(GROUND_WIDTH) * GROUND_HEIGHT, USE_NONE)
{
}

void GroundMap::paintWild(const MapNoise& noise)
{
    for (int row = 0; row < GROUND_HEIGHT; ++row)
    {
        for (int column = 0; column < GROUND_WIDTH; ++column)
        {
            const float x = static_cast<float>(MAP_ORIGIN_X + column * GROUND_CELL);
            const float z = static_cast<float>(MAP_ORIGIN_Z + row * GROUND_CELL);
            const int cell = row * GROUND_WIDTH + column;
            const float bare = noise.layered(x + 1300.0f, z, 70.0f);
            const float wood = noise.layered(x, z, 95.0f);
            raise(cell, DIRT, (bare - 0.56f) * 5.0f);
            raise(cell, LUSH, (wood - 0.42f) * 3.0f);
        }
    }
}

void GroundMap::paintBlock(const MapBlock& block, const MapWarp& warp, const UseRule& rule)
{
    constexpr float STEP = 1.4f;
    // 길과 블록 사이에 틈이 남지 않게 길 쪽으로 조금 넓혀 칠한다.
    for (float z = block.rect.z0 - 1.0f; z <= block.rect.z1 + 1.0f; z += STEP)
    {
        for (float x = block.rect.x0 - 1.0f; x <= block.rect.x1 + 1.0f; x += STEP)
        {
            const MapPoint at = warp.apply(MapPoint{ x, z });
            const int cell = cellAt(at.x, at.z);
            if (cell < 0 || uses[static_cast<std::size_t>(cell)] != USE_NONE)
            {
                continue;
            }
            const std::size_t first = static_cast<std::size_t>(cell) * CHANNELS;
            if (block.use != USE_RURAL && block.use != USE_PARK)
            {
                // 가꾼 땅은 맨흙이 드물다.
                pixels[first + DIRT] = static_cast<std::uint8_t>(pixels[first + DIRT] / 3);
                pixels[first + LUSH] = 0;
            }
            uses[static_cast<std::size_t>(cell)] = static_cast<std::uint8_t>(block.use);
            raise(cell, CONCRETE, rule.concrete);
            raise(cell, LUSH, rule.lush);
        }
    }
}

void GroundMap::paintCreek(const std::vector<MapPoint>& creek)
{
    for (const MapPoint& point : creek)
    {
        for (float dz = -CREEK_BANK; dz <= CREEK_BANK; dz += static_cast<float>(GROUND_CELL))
        {
            for (float dx = -CREEK_BANK; dx <= CREEK_BANK; dx += static_cast<float>(GROUND_CELL))
            {
                const int cell = cellAt(point.x + dx, point.z + dz);
                const float distance = std::hypot(dx, dz);
                if (cell < 0 || distance > CREEK_BANK)
                {
                    continue;
                }
                uses[static_cast<std::size_t>(cell)] = USE_PARK;
                const std::size_t first = static_cast<std::size_t>(cell) * CHANNELS;
                pixels[first + CONCRETE] = 0;
                raise(cell, DIRT, (CREEK_BED - distance) * 0.5f);
                raise(cell, LUSH, (CREEK_BANK - distance) * 0.12f);
            }
        }
    }
}

void GroundMap::paintConcrete(const MapBox& box)
{
    const float cosA = std::cos(box.yaw);
    const float sinA = std::sin(box.yaw);
    for (float v = -box.halfZ; v <= box.halfZ; v += 1.0f)
    {
        for (float u = -box.halfX; u <= box.halfX; u += 1.0f)
        {
            const int cell = cellAt(box.center.x + u * cosA + v * sinA, box.center.z - u * sinA + v * cosA);
            if (cell >= 0)
            {
                raise(cell, CONCRETE, 1.0f);
            }
        }
    }
}

int GroundMap::useAt(float x, float z) const
{
    const int cell = cellAt(x, z);
    if (cell < 0)
    {
        return USE_NONE;
    }
    return uses[static_cast<std::size_t>(cell)];
}

const std::vector<std::uint8_t>& GroundMap::getPixels() const
{
    return pixels;
}

int GroundMap::cellAt(float x, float z) const
{
    const int column = static_cast<int>(std::floor((x - static_cast<float>(MAP_ORIGIN_X)) / GROUND_CELL));
    const int row = static_cast<int>(std::floor((z - static_cast<float>(MAP_ORIGIN_Z)) / GROUND_CELL));
    if (column < 0 || row < 0 || column >= GROUND_WIDTH || row >= GROUND_HEIGHT)
    {
        return -1;
    }
    return row * GROUND_WIDTH + column;
}

void GroundMap::raise(int cell, int channel, float value)
{
    std::uint8_t& pixel = pixels[static_cast<std::size_t>(cell) * CHANNELS + static_cast<std::size_t>(channel)];
    pixel = std::max(pixel, static_cast<std::uint8_t>(std::clamp(value, 0.0f, 1.0f) * 255.0f));
}
