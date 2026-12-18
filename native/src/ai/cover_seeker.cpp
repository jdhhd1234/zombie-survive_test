#include "cover_seeker.hpp"
#include "combat_tuning.hpp"

#include <cmath>

void CoverSeeker::begin(const CrowdData& crowd, const NavWorld& nav)
{
    owner.assign(nav.getCover().size(), NO_UID);
    const AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < agent.coverIndex.size(); ++i)
    {
        const int point = agent.coverIndex[i];
        if (point >= 0 && static_cast<std::size_t>(point) < owner.size())
        {
            owner[static_cast<std::size_t>(point)] = agent.uid[i];
        }
    }
}

bool CoverSeeker::seek(CrowdData& crowd, const NavWorld& nav, std::size_t soldier, float slotX, float slotZ,
    float threatX, float threatZ, float delta)
{
    AgentData& agent = crowd.agent;
    if (agent.coverIndex[soldier] >= 0 && usable(crowd, nav, soldier, agent.coverIndex[soldier], threatX, threatZ))
    {
        return true;
    }
    release(crowd, soldier);
    agent.coverRetry[soldier] -= delta;
    if (agent.coverRetry[soldier] > 0.0f)
    {
        return false;
    }
    agent.coverRetry[soldier] = COVER_RETRY;

    const std::vector<CoverPoint>& points = nav.getCover();
    nav.coverNear(crowd.x[soldier], crowd.z[soldier], COVER_SEARCH, nearby);
    int best = -1;
    float bestScore = 0.0f;
    for (const int index : nearby)
    {
        if (!usable(crowd, nav, soldier, index, threatX, threatZ))
        {
            continue;
        }
        const CoverPoint& point = points[static_cast<std::size_t>(index)];
        const float selfDx = point.x - crowd.x[soldier];
        const float selfDz = point.z - crowd.z[soldier];
        const float slotDx = point.x - slotX;
        const float slotDz = point.z - slotZ;
        const float score = std::sqrt(selfDx * selfDx + selfDz * selfDz)
            + COVER_SLOT_WEIGHT * std::sqrt(slotDx * slotDx + slotDz * slotDz);
        if (best < 0 || score < bestScore)
        {
            best = index;
            bestScore = score;
        }
    }
    if (best < 0)
    {
        return false;
    }
    agent.coverIndex[soldier] = best;
    owner[static_cast<std::size_t>(best)] = agent.uid[soldier];
    return true;
}

void CoverSeeker::release(CrowdData& crowd, std::size_t soldier)
{
    int& point = crowd.agent.coverIndex[soldier];
    if (point >= 0 && static_cast<std::size_t>(point) < owner.size()
        && owner[static_cast<std::size_t>(point)] == crowd.agent.uid[soldier])
    {
        owner[static_cast<std::size_t>(point)] = NO_UID;
    }
    point = -1;
}

bool CoverSeeker::usable(const CrowdData& crowd, const NavWorld& nav, std::size_t soldier, int point,
    float threatX, float threatZ) const
{
    const std::vector<CoverPoint>& points = nav.getCover();
    if (point < 0 || static_cast<std::size_t>(point) >= points.size())
    {
        return false;
    }
    const CoverPoint& cover = points[static_cast<std::size_t>(point)];
    const std::uint32_t taken = owner[static_cast<std::size_t>(point)];
    if (!cover.valid || (taken != NO_UID && taken != crowd.agent.uid[soldier]))
    {
        return false;
    }
    // 엄폐물이 나와 위협 사이에 있어야 한다. normal은 엄폐물 바깥쪽이므로 위협은 그 반대편이다.
    const float dx = threatX - cover.x;
    const float dz = threatZ - cover.z;
    const float distance = std::sqrt(dx * dx + dz * dz);
    if (distance < COVER_ABANDON + 2.0f)
    {
        return false;
    }
    return -(cover.normalX * dx + cover.normalZ * dz) / distance > COVER_FACING;
}
