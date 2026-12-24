#include "crowd_buffer_writer.hpp"

#include <cmath>

constexpr int FLOATS_PER_INSTANCE = 16;

void CrowdBufferWriter::write(const CrowdData& crowd, const std::vector<std::uint8_t>& lods, const std::vector<AnimFrame>& frames)
{
    for (auto& row : counts)
    {
        row.fill(0);
    }
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (lods[i] != LOD_HIDDEN)
        {
            ++counts[crowd.kind[i]][lods[i]];
        }
    }

    std::array<std::array<float*, LOD_COUNT>, UNIT_KIND_COUNT> cursors{};
    for (int kind = 0; kind < UNIT_KIND_COUNT; ++kind)
    {
        for (int lod = 0; lod < LOD_COUNT; ++lod)
        {
            reserve(kind, lod, counts[kind][lod]);
            if (capacities[kind][lod] > 0)
            {
                cursors[kind][lod] = buffers[kind][lod].ptrw();
            }
        }
    }

    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (lods[i] == LOD_HIDDEN)
        {
            continue;
        }

        // 행 우선 3x4 행렬: Y축 회전 후 이동. 모델의 +Z가 진행 방향을 향한다.
        const float c = std::cos(crowd.heading[i]);
        const float s = std::sin(crowd.heading[i]);
        float*& out = cursors[crowd.kind[i]][lods[i]];
        out[0] = c;
        out[1] = 0.0f;
        out[2] = s;
        out[3] = crowd.x[i];
        out[4] = 0.0f;
        out[5] = 1.0f;
        out[6] = 0.0f;
        out[7] = crowd.altitude[i];
        out[8] = -s;
        out[9] = 0.0f;
        out[10] = c;
        out[11] = crowd.z[i];
        // custom data = (프레임 A, 프레임 B, 보간 비율, 색조 번호). 색조는 아직 쓰지 않는다.
        out[12] = frames[i].frameA;
        out[13] = frames[i].frameB;
        out[14] = frames[i].blend;
        out[15] = 0.0f;
        out += FLOATS_PER_INSTANCE;
    }
}

const godot::PackedFloat32Array& CrowdBufferWriter::getBuffer(int kind, int lod) const
{
    return buffers[kind][lod];
}

int CrowdBufferWriter::getCount(int kind, int lod) const
{
    return counts[kind][lod];
}

int CrowdBufferWriter::getCapacity(int kind, int lod) const
{
    return capacities[kind][lod];
}

void CrowdBufferWriter::reserve(int kind, int lod, int count)
{
    // MultiMesh 버퍼는 크기가 instance_count와 같아야 하므로 2배씩만 키워 재할당을 줄인다.
    int capacity = capacities[kind][lod];
    if (count <= capacity)
    {
        return;
    }
    if (capacity == 0)
    {
        capacity = 64;
    }
    while (capacity < count)
    {
        capacity *= 2;
    }
    capacities[kind][lod] = capacity;
    buffers[kind][lod].resize(capacity * FLOATS_PER_INSTANCE);
}
