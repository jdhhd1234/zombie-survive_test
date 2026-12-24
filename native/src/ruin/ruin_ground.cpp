#include "ruin_ground.hpp"

#include <algorithm>

std::vector<float> RuinGround::findBoxes(const RuinModel& model, const RuinSite& site) const
{
    std::vector<float> boxes;
    const RuinFrame& frame = model.frame;
    const RuinBody& body = site.body;
    for (std::size_t i = 0; i < frame.elements.size(); ++i)
    {
        const RuinElement& element = frame.elements[i];
        const bool blocks = element.type == RUIN_WALL || element.type == RUIN_COLUMN;
        if (blocks && element.storey == 0 && body.state[i] != RUIN_FALLEN)
        {
            addBox(site, element.center, element.half, boxes);
        }
    }

    // 잔해 더미는 가로로 이어진 칸을 상자 하나로 묶는다.
    for (int z = 0; z < body.pileDepth; ++z)
    {
        int first = -1;
        float highest = 0.0f;
        for (int x = 0; x <= body.pileWidth; ++x)
        {
            float height = 0.0f;
            if (x < body.pileWidth)
            {
                height = body.pile[static_cast<std::size_t>(z * body.pileWidth + x)];
            }
            if (height * site.scale > RUIN_BLOCK_HEIGHT)
            {
                if (first < 0)
                {
                    first = x;
                    highest = 0.0f;
                }
                highest = std::max(highest, height);
                continue;
            }
            if (first >= 0)
            {
                const float width = static_cast<float>(x - first) * RUIN_PILE_CELL;
                const godot::Vector3 half(width * 0.5f, highest * 0.5f, RUIN_PILE_CELL * 0.5f);
                const godot::Vector3 center(
                    frame.minX - RUIN_PILE_MARGIN + static_cast<float>(first) * RUIN_PILE_CELL + half.x, half.y,
                    frame.minZ - RUIN_PILE_MARGIN + static_cast<float>(z) * RUIN_PILE_CELL + half.z);
                addBox(site, center, half, boxes);
                first = -1;
            }
        }
    }
    return boxes;
}

void RuinGround::addBox(const RuinSite& site, const godot::Vector3& center, const godot::Vector3& half,
    std::vector<float>& boxes) const
{
    const float x = static_cast<float>(center.x) * site.scale;
    const float z = static_cast<float>(center.z) * site.scale;
    boxes.insert(boxes.end(),
        { site.originX + x * site.cosA + z * site.sinA, site.originZ - x * site.sinA + z * site.cosA,
            static_cast<float>(half.x) * 2.0f * site.scale, static_cast<float>(half.z) * 2.0f * site.scale, site.yaw,
            static_cast<float>(center.y + half.y) * site.scale });
}
