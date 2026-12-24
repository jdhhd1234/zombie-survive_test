#include "squad_combat.hpp"
#include "combat_tuning.hpp"

#include <cmath>

void SquadCombat::setSeed(int seed)
{
    random.seed(static_cast<std::uint32_t>(seed));
}

void SquadCombat::update(CrowdData& crowd, const GroupData& groups, bool hasAmmo, float delta)
{
    const std::size_t groupCount = groups.targetX.size();
    report.deaths.assign(groupCount, 0);
    report.shots.assign(groupCount, 0);
    report.kills.assign(groupCount, 0);
    report.shotEvents.clear();
    report.shoutEvents.clear();
    report.deathEvents.clear();
    senses.sense(crowd, scratch);
    horde.age(crowd, scratch, delta);
    horde.spot(crowd, scratch);
    horde.relay(crowd, scratch, random, report);
    zombies.update(crowd, scratch, delta);
    soldiers.update(crowd, groups, scratch, random, hasAmmo, delta, report);
    applyStrikes(crowd);
    horde.hearShots(crowd, scratch, random, report.shotEvents);
    horde.hearShots(crowd, scratch, random, strikeSounds);
    countDeaths(crowd);
}

void SquadCombat::addStrike(const Strike& strike)
{
    strikes.push_back(strike);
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

int SquadCombat::getKills(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.kills[static_cast<std::size_t>(group)];
}

const std::vector<float>& SquadCombat::getDeathEvents() const
{
    return report.deathEvents;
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

void SquadCombat::applyStrikes(CrowdData& crowd)
{
    strikeSounds.clear();
    for (const Strike& strike : strikes)
    {
        if (strike.loud)
        {
            strikeSounds.insert(strikeSounds.end(), { strike.fromX, strike.fromZ, strike.x, strike.z, 1.0f });
        }
        scratch.zombieGrid.query(strike.x, strike.z, strike.radius, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            const std::size_t zombie = static_cast<std::size_t>(j);
            const float dx = crowd.x[zombie] - strike.x;
            const float dz = crowd.z[zombie] - strike.z;
            const float distance = std::sqrt(dx * dx + dz * dz);
            if (distance > strike.radius)
            {
                continue;
            }
            crowd.agent.hp[zombie] -= strike.damage * (1.0f - STRIKE_FALLOFF * distance / strike.radius);
            crowd.agent.stagger[zombie] = STAGGER_TIME;
            crowd.agent.aggro[zombie] = 1;
        }
    }
    strikes.clear();
}

void SquadCombat::countDeaths(const CrowdData& crowd)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const bool fought = scratch.isPrey[i] != 0 || scratch.isZombie[i] != 0;
        if (fought && crowd.agent.hp[i] <= 0.0f)
        {
            ++report.deaths[static_cast<std::size_t>(crowd.group[i])];
            report.deathEvents.insert(report.deathEvents.end(), { crowd.x[i], crowd.z[i], crowd.heading[i],
                static_cast<float>(crowd.kind[i]), -crowd.agent.hp[i] });
        }
    }
}

bool SquadCombat::hasGroup(int group) const
{
    return group >= 0 && group < static_cast<int>(report.deaths.size());
}
