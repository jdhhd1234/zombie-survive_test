#include "squad_cohesion.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SquadCohesion::update(const CrowdData& crowd, const GroupData& groups, const NavWorld& nav, CohesionData& data)
{
    const std::size_t count = crowd.x.size();
    data.laneX.assign(count, 0.0f);
    data.laneZ.assign(count, 0.0f);
    data.pushX.assign(count, 0.0f);
    data.pushZ.assign(count, 0.0f);
    data.paceScale.assign(count, 1.0f);
    data.sharedGoal.assign(count, 0);

    soldiers.clear();
    goalX.clear();
    goalZ.clear();
    for (std::size_t i = 0; i < count; ++i)
    {
        if (crowd.kind[i] < UNIT_KIND_ZOMBIE)
        {
            const std::size_t group = static_cast<std::size_t>(crowd.group[i]);
            soldiers.push_back(static_cast<int>(i));
            float x = groups.targetX[group] + crowd.offsetX[i];
            float z = groups.targetZ[group] + crowd.offsetZ[i];
            nav.pushOut(x, z, UNIT_RADIUS);
            goalX.push_back(x);
            goalZ.push_back(z);
        }
    }

    // shortcut: 병사끼리 모두 비교한다. 병사가 수백 명이 되면 SpatialGrid로 바꾼다.
    for (std::size_t a = 0; a < soldiers.size(); ++a)
    {
        judgeTeam(crowd, a, data);
        judgeSpacing(crowd, a, data);
    }
}

void SquadCohesion::judgeTeam(const CrowdData& crowd, std::size_t a, CohesionData& data) const
{
    const std::size_t i = static_cast<std::size_t>(soldiers[a]);
    float sumX = 0.0f;
    float sumZ = 0.0f;
    float sumLeft = 0.0f;
    float mates = 0.0f;
    for (std::size_t b = 0; b < soldiers.size(); ++b)
    {
        const std::size_t j = static_cast<std::size_t>(soldiers[b]);
        const float goalGap = std::hypot(goalX[b] - goalX[a], goalZ[b] - goalZ[a]);
        const bool sameGoal = goalGap < TEAM_GOAL_RADIUS;
        if (a != b && goalGap < PERSONAL_SPACE)
        {
            data.sharedGoal[i] = 1;
        }
        const bool close = std::hypot(crowd.x[j] - crowd.x[i], crowd.z[j] - crowd.z[i]) < TEAM_RADIUS;
        // 멈춰서 싸우는 동료는 기다리지 않는다.
        if (!sameGoal || !close || crowd.moveSpeed[j] > 0.0f)
        {
            continue;
        }
        sumX += goalX[b];
        sumZ += goalZ[b];
        sumLeft += std::hypot(goalX[b] - crowd.x[j], goalZ[b] - crowd.z[j]);
        mates += 1.0f;
    }
    if (mates < 2.0f)
    {
        return;
    }

    const float laneX = goalX[a] - sumX / mates;
    const float laneZ = goalZ[a] - sumZ / mates;
    const float shrink = std::min(1.0f, LANE_LIMIT / std::max(std::hypot(laneX, laneZ), 0.001f));
    data.laneX[i] = laneX * shrink;
    data.laneZ[i] = laneZ * shrink;

    const float left = std::hypot(goalX[a] - crowd.x[i], goalZ[a] - crowd.z[i]);
    if (sumLeft / mates - left > LEAD_LIMIT)
    {
        data.paceScale[i] = LEAD_PACE;
    }
}

void SquadCohesion::judgeSpacing(const CrowdData& crowd, std::size_t a, CohesionData& data) const
{
    const std::size_t i = static_cast<std::size_t>(soldiers[a]);
    float pushX = 0.0f;
    float pushZ = 0.0f;
    for (std::size_t b = 0; b < soldiers.size(); ++b)
    {
        const std::size_t j = static_cast<std::size_t>(soldiers[b]);
        float dx = crowd.x[i] - crowd.x[j];
        float dz = crowd.z[i] - crowd.z[j];
        float distance = std::hypot(dx, dz);
        if (a == b || distance >= PERSONAL_SPACE)
        {
            continue;
        }
        const float strength = 1.0f - distance / PERSONAL_SPACE;
        if (distance < 0.01f)
        {
            // 완전히 겹치면 방향이 없으므로 번호마다 다른 쪽으로 흩어진다.
            dx = std::cos(static_cast<float>(a) * 2.4f);
            dz = std::sin(static_cast<float>(a) * 2.4f);
            distance = 1.0f;
        }
        pushX += dx / distance * strength;
        pushZ += dz / distance * strength;
    }
    const float shrink = 1.0f / std::max(1.0f, std::hypot(pushX, pushZ));
    data.pushX[i] = pushX * shrink;
    data.pushZ[i] = pushZ * shrink;
}
