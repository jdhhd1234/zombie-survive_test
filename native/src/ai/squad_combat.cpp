#include "squad_combat.hpp"
#include "combat_tuning.hpp"

#include <algorithm>

void SquadCombat::setSeed(int seed)
{
    random.seed(static_cast<std::uint32_t>(seed));
}

void SquadCombat::update(CrowdData& crowd, const GroupData& groups, bool hasAmmo, float delta)
{
    resetReport(groups.targetX.size());
    senses.sense(crowd, scratch);
    zombies.update(crowd, scratch, delta);
    soldiers.update(crowd, groups, scratch, random, hasAmmo, delta, report);
    countDeaths(crowd);
}

void SquadCombat::alertGroup(CrowdData& crowd, int group)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group && crowd.kind[i] == UNIT_KIND_ZOMBIE)
        {
            crowd.aggro[i] = 1;
        }
    }
}

int SquadCombat::getDeaths(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.deaths[group];
}

int SquadCombat::getShots(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.shots[group];
}

float SquadCombat::getCohesion(int group) const
{
    if (!hasGroup(group) || report.members[group] == 0)
    {
        return 0.0f;
    }
    return static_cast<float>(report.allySum[group]) / static_cast<float>(report.members[group]);
}

int SquadCombat::getPanicking(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.panicking[group];
}

void SquadCombat::resetReport(std::size_t groupCount)
{
    report.deaths.assign(groupCount, 0);
    report.shots.assign(groupCount, 0);
    report.members.assign(groupCount, 0);
    report.allySum.assign(groupCount, 0);
    report.panicking.assign(groupCount, 0);
}

void SquadCombat::countDeaths(CrowdData& crowd)
{
    const float radiusSq = COHESION_RADIUS * COHESION_RADIUS;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const bool fought = scratch.isSoldier[i] != 0 || scratch.isZombie[i] != 0;
        if (!fought || crowd.hp[i] > 0.0f)
        {
            continue;
        }
        ++report.deaths[crowd.group[i]];
        if (scratch.isZombie[i] != 0)
        {
            continue;
        }

        // 눈앞에서 동료가 쓰러지면 주변 병사가 겁에 질린다.
        scratch.soldierGrid.query(crowd.x[i], crowd.z[i], COHESION_RADIUS, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            const float dx = crowd.x[j] - crowd.x[i];
            const float dz = crowd.z[j] - crowd.z[i];
            if (crowd.hp[j] > 0.0f && dx * dx + dz * dz <= radiusSq)
            {
                const float share = FEAR_SHARE / (FEAR_SHARE + static_cast<float>(scratch.allies[j]));
                crowd.stress[j] = std::min(STRESS_MAX, crowd.stress[j] + STRESS_PER_ALLY_DEATH * share);
            }
        }
    }
}

bool SquadCombat::hasGroup(int group) const
{
    return group >= 0 && group < static_cast<int>(report.deaths.size());
}
