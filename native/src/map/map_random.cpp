#include "map_random.hpp"

#include <algorithm>
#include <cmath>

MapRandom::MapRandom(std::uint64_t seed)
    : state(seed * 0x9E3779B97F4A7C15ull + 1)
{
}

float MapRandom::uniform()
{
    // splitmix64
    state += 0x9E3779B97F4A7C15ull;
    std::uint64_t value = state;
    value = (value ^ (value >> 30)) * 0xBF58476D1CE4E5B9ull;
    value = (value ^ (value >> 27)) * 0x94D049BB133111EBull;
    value ^= value >> 31;
    return static_cast<float>(value >> 40) / static_cast<float>(1 << 24);
}

float MapRandom::range(float low, float high)
{
    return low + (high - low) * uniform();
}

int MapRandom::index(int count)
{
    return std::min(count - 1, static_cast<int>(uniform() * static_cast<float>(count)));
}

bool MapRandom::chance(float probability)
{
    return uniform() < probability;
}

int MapRandom::pick(const MapChoices& choices)
{
    float total = 0.0f;
    for (const float weight : choices.weights)
    {
        total += weight;
    }
    float left = uniform() * total;
    for (std::size_t i = 0; i + 1 < choices.models.size(); ++i)
    {
        left -= choices.weights[i];
        if (left < 0.0f)
        {
            return choices.models[i];
        }
    }
    return choices.models.back();
}

MapNoise::MapNoise(std::uint32_t seed)
    : seed(seed)
{
}

float MapNoise::smooth(float x, float z, float length) const
{
    const float u = x / length;
    const float v = z / length;
    const float cellX = std::floor(u);
    const float cellZ = std::floor(v);
    const int ix = static_cast<int>(cellX);
    const int iz = static_cast<int>(cellZ);
    float fx = u - cellX;
    float fz = v - cellZ;
    fx = fx * fx * (3.0f - 2.0f * fx);
    fz = fz * fz * (3.0f - 2.0f * fz);
    const float top = corner(ix, iz) + (corner(ix + 1, iz) - corner(ix, iz)) * fx;
    const float bottom = corner(ix, iz + 1) + (corner(ix + 1, iz + 1) - corner(ix, iz + 1)) * fx;
    return top + (bottom - top) * fz;
}

float MapNoise::layered(float x, float z, float length) const
{
    return smooth(x, z, length) * 0.6f + smooth(x + 371.0f, z - 119.0f, length * 0.45f) * 0.28f
        + smooth(x - 57.0f, z + 233.0f, length * 0.2f) * 0.12f;
}

float MapNoise::corner(int x, int z) const
{
    std::uint32_t value = static_cast<std::uint32_t>(x) * 374761393u + static_cast<std::uint32_t>(z) * 668265263u
        + seed * 2246822519u;
    value = (value ^ (value >> 13)) * 1274126177u;
    value ^= value >> 16;
    return static_cast<float>(value & 0xFFFFFFu) / static_cast<float>(0xFFFFFF);
}
