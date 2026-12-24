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
    report.blastEvents.clear();
    report.vehicleDamage.assign(vehicles.size(), 0.0f);
    report.vehicleBlast.assign(vehicles.size(), 0.0f);
    senses.sense(crowd, scratch);
    vehicleSenses.sense(crowd, vehicles, scratch);
    horde.age(crowd, scratch, delta);
    horde.spot(crowd, scratch);
    horde.relay(crowd, scratch, random, report);
    zombies.update(crowd, scratch, delta, report);
    soldiers.update(crowd, groups, scratch, random, hasAmmo, delta, report);
    applyStrikes(crowd);
    explodeBoomers(crowd);
    horde.hearShots(crowd, scratch, random, report.shotEvents);
    horde.hearShots(crowd, scratch, random, strikeSounds);
    countDeaths(crowd);
}

void SquadCombat::addStrike(const Strike& strike)
{
    strikes.push_back(strike);
}

void SquadCombat::setVehicles(const std::vector<NavObstacle>& list)
{
    vehicles = list;
}

const std::vector<float>& SquadCombat::getBlastEvents() const
{
    return report.blastEvents;
}

const std::vector<float>& SquadCombat::getVehicleBites() const
{
    return report.vehicleDamage;
}

const std::vector<float>& SquadCombat::getVehicleBlasts() const
{
    return report.vehicleBlast;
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
        if (KIND_IS_ZOMBIE[crowd.kind[i]] && crowd.agent.hp[i] > 0.0f && crowd.agent.aggro[i] != 0)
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
        applyStrike(crowd, strike);
    }
    strikes.clear();
}

void SquadCombat::applyStrike(CrowdData& crowd, const Strike& strike)
{
    if (strike.loud)
    {
        strikeSounds.insert(strikeSounds.end(), { strike.fromX, strike.fromZ, strike.x, strike.z, 1.0f, 0.0f });
    }
    hurt(crowd, strike, scratch.zombieGrid);
    if (strike.hostile)
    {
        hurt(crowd, strike, scratch.preyGrid);
        hurtVehicles(strike);
    }
    if (strike.loud && strike.radius >= BLAST_MIN_RADIUS)
    {
        report.blastEvents.insert(
            report.blastEvents.end(), { strike.x, strike.z, strike.radius, strike.damage, 0.0f });
    }
}

void SquadCombat::hurt(CrowdData& crowd, const Strike& strike, const SpatialGrid& grid)
{
    grid.query(strike.x, strike.z, strike.radius, scratch.nearby);
    for (const int j : scratch.nearby)
    {
        const std::size_t unit = static_cast<std::size_t>(j);
        const float dx = crowd.x[unit] - strike.x;
        const float dz = crowd.z[unit] - strike.z;
        const float distance = std::sqrt(dx * dx + dz * dz);
        const bool overhead = crowd.altitude[unit] > FLY_BITE_HEIGHT && strike.radius > DIRECT_FIRE_RADIUS;
        if (distance > strike.radius || overhead)
        {
            continue;
        }
        crowd.agent.hp[unit] -= strike.damage * (1.0f - STRIKE_FALLOFF * distance / strike.radius);
        crowd.agent.stagger[unit] = STAGGER_TIME;
        crowd.agent.aggro[unit] = 1;
    }
}

void SquadCombat::hurtVehicles(const Strike& strike)
{
    for (std::size_t v = 0; v < vehicles.size(); ++v)
    {
        float nearX = 0.0f;
        float nearZ = 0.0f;
        const float distance = vehicleSenses.distanceTo(vehicles[v], strike.x, strike.z, nearX, nearZ);
        if (distance < strike.radius)
        {
            report.vehicleBlast[v] += strike.damage * (1.0f - STRIKE_FALLOFF * distance / strike.radius);
        }
    }
}

void SquadCombat::explodeBoomers(CrowdData& crowd)
{
    exploded.assign(crowd.x.size(), 0);
    bool again = true;
    while (again)
    {
        again = false;
        for (std::size_t i = 0; i < crowd.x.size(); ++i)
        {
            if (crowd.kind[i] != UNIT_KIND_BOOMER || crowd.agent.hp[i] > 0.0f || exploded[i] != 0)
            {
                continue;
            }
            exploded[i] = 1;
            again = true;
            applyStrike(crowd, Strike{ crowd.x[i], crowd.z[i], crowd.x[i], crowd.z[i], BOOMER_RADIUS,
                BOOMER_DAMAGE, true, true });
            report.blastEvents.back() = 1.0f;
        }
    }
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
