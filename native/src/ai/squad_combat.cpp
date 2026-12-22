#include "squad_combat.hpp"

void SquadCombat::setSeed(int seed)
{
    random.seed(static_cast<std::uint32_t>(seed));
}

void SquadCombat::update(CrowdData& crowd, const GroupData& groups, bool hasAmmo, float delta)
{
    const std::size_t groupCount = groups.targetX.size();
    report.deaths.assign(groupCount, 0);
    report.shots.assign(groupCount, 0);
    report.shotEvents.clear();
    report.shoutEvents.clear();
    senses.sense(crowd, scratch);
    horde.age(crowd, scratch, delta);
    horde.spot(crowd, scratch);
    horde.relay(crowd, scratch, random, report);
    zombies.update(crowd, scratch, delta);
    soldiers.update(crowd, groups, scratch, random, hasAmmo, delta, report);
    horde.hearShots(crowd, scratch, random, report.shotEvents);
    countDeaths(crowd);
}

int SquadCombat::getDeaths(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.deaths[static_cast<std::size_t>(group)];
}

int SquadCombat::getShots(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.shots[static_cast<std::size_t>(group)];
}

const std::vector<float>& SquadCombat::getShotEvents() const
{
    return report.shotEvents;
}

const std::vector<float>& SquadCombat::getShoutEvents() const
{
    return report.shoutEvents;
}

int SquadCombat::countAlertedZombies(const CrowdData& crowd) const
{
    int count = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.kind[i] == UNIT_KIND_ZOMBIE && crowd.agent.hp[i] > 0.0f && crowd.agent.aggro[i] != 0)
        {
            ++count;
        }
    }
    return count;
}

void SquadCombat::countDeaths(const CrowdData& crowd)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const bool fought = scratch.isSoldier[i] != 0 || scratch.isZombie[i] != 0;
        if (fought && crowd.agent.hp[i] <= 0.0f)
        {
            ++report.deaths[static_cast<std::size_t>(crowd.group[i])];
        }
    }
}

bool SquadCombat::hasGroup(int group) const
{
    return group >= 0 && group < static_cast<int>(report.deaths.size());
}
