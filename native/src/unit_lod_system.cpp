#include "unit_lod_system.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

#include <algorithm>

void UnitLodSystem::configure(const godot::PackedFloat32Array& minPixels, const godot::PackedInt32Array& capacities)
{
    ERR_FAIL_COND_MSG(minPixels.size() != LOD_COUNT || capacities.size() != LOD_COUNT,
        "configure() needs one value per LOD level.");

    for (int lod = 0; lod < LOD_COUNT; ++lod)
    {
        rules[lod] = LodRule{ minPixels[lod], capacities[lod] };
    }
}

godot::PackedByteArray UnitLodSystem::selectLods(const godot::PackedFloat32Array& screenPixels)
{
    const std::size_t count = static_cast<std::size_t>(screenPixels.size());
    units.screenPixels.assign(screenPixels.ptr(), screenPixels.ptr() + count);
    units.lod.resize(count, LOD_HIDDEN);

    selector.selectLods(rules, units);

    godot::PackedByteArray result;
    result.resize(screenPixels.size());
    std::copy(units.lod.begin(), units.lod.end(), result.ptrw());
    return result;
}

void UnitLodSystem::_bind_methods()
{
    godot::ClassDB::bind_method(godot::D_METHOD("configure", "min_pixels", "capacities"), &UnitLodSystem::configure);
    godot::ClassDB::bind_method(godot::D_METHOD("select_lods", "screen_pixels"), &UnitLodSystem::selectLods);

    BIND_CONSTANT(LOD_COUNT);
    BIND_CONSTANT(LOD_HIDDEN);
}
