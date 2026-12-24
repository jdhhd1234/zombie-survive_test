#include "map_warp.hpp"

#include <algorithm>
#include <cmath>

constexpr float STRAIGHT_MARGIN = 12.0f; // 곧은 자리를 두르는 길까지 곧게 둔다
constexpr float WARP_LENGTH = 210.0f;    // 휘는 무늬 하나의 길이
constexpr float FADE = 90.0f;
constexpr float DOWNTOWN_HALF = 150.0f;

MapWarp::MapWarp(std::uint32_t seed, const MapRect& city, const MapPlan& plan, float size)
    : noise(seed ^ 0x5bd1e995u), city(city), size(size)
{
    for (const MapSite& site : plan.sites)
    {
        straight.push_back(site.rect);
    }
    straight.push_back(MapRect{ plan.downtown.x - DOWNTOWN_HALF, plan.downtown.z - DOWNTOWN_HALF,
        plan.downtown.x + DOWNTOWN_HALF, plan.downtown.z + DOWNTOWN_HALF });
    straight.push_back(MapRect{ city.x0 - 400.0f, -1.0f, city.x1, 1.0f }); // 기지에서 나가는 큰길
}

MapPoint MapWarp::apply(const MapPoint& point) const
{
    float room = std::min({ point.x - city.x0, city.x1 - point.x, point.z - city.z0, city.z1 - point.z });
    for (const MapRect& rect : straight)
    {
        room = std::min(room, distanceTo(rect, point) - STRAIGHT_MARGIN);
    }
    if (room <= 0.0f)
    {
        return point;
    }
    const float t = std::min(1.0f, room / FADE);
    const float bend = size * 2.0f * t * t * (3.0f - 2.0f * t);
    MapPoint out;
    out.x = point.x + (noise.smooth(point.x, point.z, WARP_LENGTH) - 0.5f) * bend;
    out.z = point.z + (noise.smooth(point.x + 900.0f, point.z - 700.0f, WARP_LENGTH) - 0.5f) * bend;
    return out;
}

float MapWarp::yawAlong(const MapPoint& point, float dirX, float dirZ) const
{
    constexpr float REACH = 5.0f;
    const MapPoint from = apply(MapPoint{ point.x - dirX * REACH, point.z - dirZ * REACH });
    const MapPoint to = apply(MapPoint{ point.x + dirX * REACH, point.z + dirZ * REACH });
    return std::atan2(to.x - from.x, to.z - from.z);
}

float MapWarp::distanceTo(const MapRect& rect, const MapPoint& point) const
{
    const float dx = std::max({ rect.x0 - point.x, point.x - rect.x1, 0.0f });
    const float dz = std::max({ rect.z0 - point.z, point.z - rect.z1, 0.0f });
    return std::hypot(dx, dz);
}
