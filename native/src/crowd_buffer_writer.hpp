#pragma once

#include "crowd_data.hpp"
#include "unit_lod.hpp"

#include <godot_cpp/variant/packed_float32_array.hpp>

#include <array>

// 유닛 종류와 LOD별로 MultiMesh 인스턴스 버퍼(TRANSFORM_3D, 인스턴스당 float 12개)를 만든다.
class CrowdBufferWriter
{
public:
    void write(const CrowdData& crowd, const std::vector<std::uint8_t>& lods);

    const godot::PackedFloat32Array& getBuffer(int kind, int lod) const;
    int getCount(int kind, int lod) const;
    int getCapacity(int kind, int lod) const;

private:
    void reserve(int kind, int lod, int count);

    std::array<std::array<godot::PackedFloat32Array, LOD_COUNT>, UNIT_KIND_COUNT> buffers;
    std::array<std::array<int, LOD_COUNT>, UNIT_KIND_COUNT> counts{};
    std::array<std::array<int, LOD_COUNT>, UNIT_KIND_COUNT> capacities{};
};
