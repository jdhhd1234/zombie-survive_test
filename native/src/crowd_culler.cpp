#include "crowd_culler.hpp"

#include <cmath>

void CrowdCuller::computeScreenPixels(
    const CrowdData& crowd,
    const godot::Projection& projection,
    const godot::Transform3D& view,
    float viewportHeight,
    float unitHeight,
    std::vector<float>& screenPixels) const
{
    screenPixels.resize(crowd.x.size());
    const float scale = unitHeight * projection.columns[1].y * 0.5f * viewportHeight;

    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const godot::Vector3 point = view.xform(godot::Vector3(crowd.x[i], unitHeight * 0.5f + crowd.altitude[i], crowd.z[i]));
        const godot::Vector4 clip = projection.xform(godot::Vector4(point.x, point.y, point.z, 1.0f));
        if (clip.w <= 0.1f)
        {
            screenPixels[i] = 0.0f;
            continue;
        }

        // 화면 가장자리에 걸친 유닛이 잘리지 않도록 여유를 둔다.
        const float ndcX = clip.x / clip.w;
        const float ndcY = clip.y / clip.w;
        if (std::fabs(ndcX) > 1.1f || std::fabs(ndcY) > 1.2f)
        {
            screenPixels[i] = 0.0f;
            continue;
        }
        screenPixels[i] = scale / clip.w;
    }
}
