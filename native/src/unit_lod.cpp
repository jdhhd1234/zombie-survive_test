#include "unit_lod.hpp"

#include <algorithm>

int LodSelector::findWantedLod(const std::array<LodRule, LOD_COUNT>& rules, float pixels, int previousLod) const
{
    for (int lod = 0; lod < LOD_COUNT - 1; ++lod)
    {
        // 경계에서 LOD가 떨리지 않도록 올라갈 때와 내려갈 때의 기준을 다르게 둔다.
        float hysteresis = 1.15f;
        if (previousLod <= lod)
        {
            hysteresis = 0.85f;
        }
        if (pixels >= rules[lod].minPixels * hysteresis)
        {
            return lod;
        }
    }
    return LOD_COUNT - 1;
}

void LodSelector::selectLods(const std::array<LodRule, LOD_COUNT>& rules, UnitLodData& units)
{
    order.clear();
    for (int id = 0; id < static_cast<int>(units.screenPixels.size()); ++id)
    {
        if (units.screenPixels[id] > 0.0f)
        {
            order.push_back(id);
        }
        else
        {
            units.lod[id] = LOD_HIDDEN;
        }
    }

    // 화면에서 큰 유닛이 상위 LOD 자리를 먼저 차지한다.
    std::sort(order.begin(), order.end(), [&units](int a, int b)
    {
        return units.screenPixels[a] > units.screenPixels[b];
    });

    std::array<int, LOD_COUNT> used{};
    for (const int id : order)
    {
        int lod = findWantedLod(rules, units.screenPixels[id], units.lod[id]);
        while (lod < LOD_COUNT && used[lod] >= rules[lod].capacity)
        {
            ++lod;
        }

        if (lod == LOD_COUNT)
        {
            units.lod[id] = LOD_HIDDEN;
            continue;
        }

        units.lod[id] = static_cast<std::uint8_t>(lod);
        ++used[lod];
    }
}
