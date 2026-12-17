#include "combat_senses.hpp"
#include "combat_tuning.hpp"

#include <cmath>

void CombatSenses::sense(const CrowdData& crowd, CombatScratch& scratch)
{
    const std::size_t count = crowd.x.size();
    scratch.threatTarget.assign(count, -1);
    scratch.threatDist.assign(count, 0.0f);

    markUnits(crowd, scratch);
    scratch.soldierGrid.build(crowd, scratch.isSoldier, GRID_CELL);
    scratch.zombieGrid.build(crowd, scratch.isZombie, GRID_CELL);
    findThreats(crowd, scratch);
}

void CombatSenses::markUnits(const CrowdData& crowd, CombatScratch& scratch)
{
    const AgentData& agent = crowd.agent;
    const std::size_t count = crowd.x.size();
    scratch.isSoldier.assign(count, 0);
    scratch.isZombie.assign(count, 0);
    scratch.uidIndex.assign(crowd.nextUid, -1);
    for (std::size_t i = 0; i < count; ++i)
    {
        if (agent.hp[i] <= 0.0f)
        {
            continue;
        }
        if (crowd.kind[i] <= UNIT_KIND_ENGINEER)
        {
            scratch.isSoldier[i] = 1;
        }
        else if (crowd.kind[i] == UNIT_KIND_ZOMBIE)
        {
            scratch.isZombie[i] = 1;
        }
        else
        {
            continue;
        }
        scratch.uidIndex[agent.uid[i]] = static_cast<int>(i);
    }
}

void CombatSenses::findThreats(const CrowdData& crowd, CombatScratch& scratch)
{
    const AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isZombie[i] == 0)
        {
            continue;
        }

        // 가까이 보이는 병사가 먼저다. 이미 병사를 본 좀비는 더 멀리까지 쫓아간다.
        float sight = AGGRO_RADIUS;
        if (agent.aggro[i] != 0)
        {
            sight = CHASE_RADIUS;
        }
        float bestSq = sight * sight;
        int best = -1;
        scratch.soldierGrid.query(crowd.x[i], crowd.z[i], sight, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            const float dx = crowd.x[j] - crowd.x[i];
            const float dz = crowd.z[j] - crowd.z[i];
            const float distanceSq = dx * dx + dz * dz;
            if (distanceSq < bestSq)
            {
                bestSq = distanceSq;
                best = j;
            }
        }

        // 보이는 병사가 없으면 소리를 따라간다. 처음 보는 좀비는 방금 총을 쏜 병사의 소리를,
        // 경보를 들은 좀비는 더 먼 병사의 기척을 듣는다. 다가가면서 시야에 들어오므로
        // 가장 가까운 병사를 찾을 필요는 없다.
        if (best < 0)
        {
            const bool alerted = agent.aggro[i] != 0;
            float radius = NOISE_RADIUS;
            if (alerted)
            {
                radius = HUNT_RADIUS;
            }
            const float radiusSq = radius * radius;
            scratch.soldierGrid.query(crowd.x[i], crowd.z[i], radius, scratch.nearby);
            for (const int j : scratch.nearby)
            {
                const float dx = crowd.x[j] - crowd.x[i];
                const float dz = crowd.z[j] - crowd.z[i];
                const float distanceSq = dx * dx + dz * dz;
                if ((alerted || agent.cooldown[j] > 0.0f) && distanceSq < radiusSq)
                {
                    bestSq = distanceSq;
                    best = j;
                    break;
                }
            }
        }

        scratch.threatTarget[i] = best;
        if (best >= 0)
        {
            scratch.threatDist[i] = std::sqrt(bestSq);
        }
    }
}
