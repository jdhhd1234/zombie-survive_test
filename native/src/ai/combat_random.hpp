#pragma once

#include <cstdint>

// 전투 판정용 난수. 같은 시드면 같은 전투가 나온다.
class CombatRandom
{
public:
    void seed(std::uint32_t value)
    {
        state = value;
        if (state == 0)
        {
            state = 0x9E3779B9u;
        }
    }

    // 0 이상 1 미만
    float next()
    {
        state ^= state << 13;
        state ^= state >> 17;
        state ^= state << 5;
        return static_cast<float>(state >> 8) / 16777216.0f;
    }

private:
    std::uint32_t state = 0x9E3779B9u;
};
