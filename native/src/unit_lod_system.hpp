#pragma once

#include "unit_lod.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

// LodSelector를 GDScript에서 쓸 수 있게 연결하는 클래스.
// Godot에 등록하려면 RefCounted 상속이 필요하다.
class UnitLodSystem : public godot::RefCounted
{
    GDCLASS(UnitLodSystem, godot::RefCounted)

public:
    // LOD 0부터 순서대로 최소 픽셀 높이와 최대 개수를 지정한다.
    void configure(const godot::PackedFloat32Array& minPixels, const godot::PackedInt32Array& capacities);

    // 유닛별 화면 높이를 받아 유닛별 LOD를 돌려준다. 255는 그리지 않음을 뜻한다.
    godot::PackedByteArray selectLods(const godot::PackedFloat32Array& screenPixels);

protected:
    static void _bind_methods();

private:
    std::array<LodRule, LOD_COUNT> rules{};
    UnitLodData units;
    LodSelector selector;
};
