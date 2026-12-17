#pragma once

#include "crowd_data.hpp"

#include <godot_cpp/variant/projection.hpp>
#include <godot_cpp/variant/transform3d.hpp>

// 카메라 기준으로 유닛마다 화면상 높이(px)를 계산한다. 화면 밖이면 0이다.
class CrowdCuller
{
public:
    void computeScreenPixels(
        const CrowdData& crowd,
        const godot::Projection& projection,
        const godot::Transform3D& view,
        float viewportHeight,
        float unitHeight,
        std::vector<float>& screenPixels) const;
};
