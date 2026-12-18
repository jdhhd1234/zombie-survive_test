#pragma once

#include "crowd_data.hpp"
#include "nav_world.hpp"

#include <vector>

// 병사가 쓸 엄폐 지점을 고르고 차지한다. 한 지점에는 한 명만 들어간다.
// 위협 쪽을 엄폐물이 가리는 지점 중, 나와 가깝고 맡은 자리에서 멀지 않은 곳을 고른다.
class CoverSeeker
{
public:
    // 이번 단계 시작에 병사들이 차지한 지점을 다시 센다.
    void begin(const CrowdData& crowd, const NavWorld& nav);
    // 지금 차지한 지점이 여전히 쓸 만하면 그대로, 아니면 새로 찾는다. 찾으면 true
    bool seek(CrowdData& crowd, const NavWorld& nav, std::size_t soldier, float slotX, float slotZ,
        float threatX, float threatZ, float delta);
    void release(CrowdData& crowd, std::size_t soldier);

private:
    bool usable(const CrowdData& crowd, const NavWorld& nav, std::size_t soldier, int point, float threatX,
        float threatZ) const;

    std::vector<std::uint32_t> owner;
    std::vector<int> nearby;
};
