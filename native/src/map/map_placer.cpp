#include "map_placer.hpp"

#include <cmath>

MapBox MapPlacer::boxOf(const MapCanvas& canvas, int model, const MapPoint& center, float yaw) const
{
    const MapFootprint& foot = canvas.footprints[static_cast<std::size_t>(model)];
    MapBox box;
    box.center = center;
    box.halfX = foot.sizeX * 0.5f;
    box.halfZ = foot.sizeZ * 0.5f;
    box.yaw = yaw;
    return box;
}

bool MapPlacer::place(MapCanvas& canvas, int model, const MapPoint& center, float yaw, float gap,
    std::uint8_t forbidden) const
{
    const MapBox box = boxOf(canvas, model, center, yaw);
    if ((canvas.grid.flagsUnder(box, 0.4f) & forbidden) != 0)
    {
        return false;
    }
    if ((canvas.grid.flagsUnder(box, gap) & TAKEN_SOLID) != 0)
    {
        return false;
    }
    canvas.grid.paintBox(box, TAKEN_SOLID);
    add(canvas, model, center, yaw, 1.0f);
    return true;
}

void MapPlacer::add(MapCanvas& canvas, int model, const MapPoint& center, float yaw, float scale) const
{
    // 모델 원점이 바닥 중심이 아닐 수 있다.
    const MapFootprint& foot = canvas.footprints[static_cast<std::size_t>(model)];
    const float cosA = std::cos(yaw) * scale;
    const float sinA = std::sin(yaw) * scale;
    MapPlacement placement;
    placement.model = model;
    placement.x = center.x - (foot.centerX * cosA + foot.centerZ * sinA);
    placement.z = center.z - (foot.centerZ * cosA - foot.centerX * sinA);
    placement.yaw = yaw;
    placement.scale = scale;
    canvas.placements.push_back(placement);
}
