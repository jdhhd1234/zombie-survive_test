#include "combat_senses.hpp"
#include "combat_tuning.hpp"

#include <cmath>

void CombatSenses::sense(const CrowdData& crowd, CombatScratch& scratch)
{
    const std::size_t count = crowd.x.size();
    scratch.threatTarget.assign(count, -1);
    scratch.threatDist.assign(count, 0.0f);

    markUnits(crowd, scratch);
    scratch.preyGrid.build(crowd, scratch.isPrey, GRID_CELL);
    scratch.zombieGrid.build(crowd, scratch.isZombie, GRID_CELL);
    findThreats(crowd, scratch);
}

void CombatSenses::markUnits(const CrowdData& crowd, CombatScratch& scratch)
{
    const AgentData& agent = crowd.agent;
    const std::size_t count = crowd.x.size();
    scratch.isSoldier.assign(count, 0);
    scratch.isPrey.assign(count, 0);
    scratch.isZombie.assign(count, 0);
    for (std::size_t i = 0; i < count; ++i)
    {
        if (agent.hp[i] <= 0.0f)
        {
            continue;
        }
        if (crowd.kind[i] <= UNIT_KIND_ENGINEER)
        {
            scratch.isSoldier[i] = 1;
            scratch.isPrey[i] = 1;
        }
        else if (crowd.kind[i] == UNIT_KIND_CIVILIAN)
        {
            scratch.isPrey[i] = 1;
        }
        else if (crowd.kind[i] == UNIT_KIND_ZOMBIE)
        {
            scratch.isZombie[i] = 1;
        }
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

        // 가까이 보이는 사람이 먼저다. 이미 사람을 본 좀비는 더 멀리까지 쫓아간다.
        float sight = AGGRO_RADIUS;
        if (agent.aggro[i] != 0)
        {
            sight = CHASE_RADIUS;
        }
        float bestSq = sight * sight;
        int best = -1;
        scratch.preyGrid.query(crowd.x[i], crowd.z[i], sight, scratch.nearby);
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

        scratch.threatTarget[i] = best;
        if (best >= 0)
        {
            scratch.threatDist[i] = std::sqrt(bestSq);
        }
    }
}
