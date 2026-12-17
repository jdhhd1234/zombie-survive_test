#include "combat_senses.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void CombatSenses::sense(const CrowdData& crowd, CombatScratch& scratch)
{
    const std::size_t count = crowd.x.size();
    scratch.allies.assign(count, 0);
    scratch.coverAllies.assign(count, 0);
    scratch.threatTarget.assign(count, -1);
    scratch.threatDist.assign(count, 0.0f);
    scratch.claimed.assign(count, 0.0f);

    markUnits(crowd, scratch);
    scratch.soldierGrid.build(crowd, scratch.isSoldier, GRID_CELL);
    scratch.zombieGrid.build(crowd, scratch.isZombie, GRID_CELL);
    countAllies(crowd, scratch);
    findThreats(crowd, scratch);
}

void CombatSenses::markUnits(const CrowdData& crowd, CombatScratch& scratch)
{
    const std::size_t count = crowd.x.size();
    scratch.isSoldier.assign(count, 0);
    scratch.isZombie.assign(count, 0);
    for (std::size_t i = 0; i < count; ++i)
    {
        if (crowd.hp[i] <= 0.0f)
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
    }
}

void CombatSenses::countAllies(const CrowdData& crowd, CombatScratch& scratch)
{
    const float radiusSq = COHESION_RADIUS * COHESION_RADIUS;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0)
        {
            continue;
        }

        // 공황에 빠진 동료도 곁에 있다는 것만으로 힘이 되지만, 엄호는 해 주지 못한다.
        int allies = 0;
        int cover = 0;
        scratch.soldierGrid.query(crowd.x[i], crowd.z[i], COHESION_RADIUS, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            if (j == static_cast<int>(i))
            {
                continue;
            }
            const float dx = crowd.x[j] - crowd.x[i];
            const float dz = crowd.z[j] - crowd.z[i];
            if (dx * dx + dz * dz > radiusSq)
            {
                continue;
            }
            ++allies;
            if (crowd.panic[j] == 0 && crowd.reload[j] <= 0.0f && crowd.rounds[j] > TACTICAL_RELOAD_ROUNDS)
            {
                ++cover;
            }
        }
        scratch.allies[i] = std::min(allies, COHESION_CAP);
        scratch.coverAllies[i] = cover;
    }
}

void CombatSenses::findThreats(const CrowdData& crowd, CombatScratch& scratch)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isZombie[i] == 0)
        {
            continue;
        }

        // 가까이 보이는 병사가 먼저다. 이미 병사를 본 좀비는 더 멀리까지 쫓아간다.
        float sight = AGGRO_RADIUS;
        if (crowd.aggro[i] != 0)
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
            const bool alerted = crowd.aggro[i] != 0;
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
                if ((alerted || crowd.cooldown[j] > 0.0f) && distanceSq < radiusSq)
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
