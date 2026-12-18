#include "squad_combat.hpp"
#include "combat_tuning.hpp"

#include <algorithm>

void SquadCombat::setSeed(int seed)
{
    random.seed(static_cast<std::uint32_t>(seed));
}

void SquadCombat::setRadioEnabled(bool enabled)
{
    radio.setEnabled(enabled);
}

void SquadCombat::setTacticsEnabled(bool enabled)
{
    tactics.setEnabled(enabled);
}

void SquadCombat::brief(CrowdData& crowd, int group, float x, float z, float radius)
{
    ensureSquads(static_cast<std::size_t>(group) + 1);
    std::uint8_t order = ORDER_MOVE;
    if (radius > 0.0f)
    {
        order = ORDER_SECURE;
    }
    tactics.brief(crowd, squads, group, order, x, z, radius);
}

void SquadCombat::update(CrowdData& crowd, const GroupData& groups, const NavWorld& nav, bool hasAmmo, float delta)
{
    const std::size_t groupCount = groups.targetX.size();
    ensureSquads(groupCount);
    resetReport(groupCount);
    senses.sense(crowd, scratch);
    buildRoster(crowd, groupCount);
    radio.update(squads, scratch, delta);
    soldierSenses.perceive(crowd, scratch, squads, radio, delta);
    tactics.update(crowd, groups, scratch, squads, delta);
    teams.organize(crowd, scratch, squads);
    callForSupport(crowd, delta);
    morale.update(crowd, scratch, squads, hasAmmo, delta);
    zombies.update(crowd, scratch, delta);
    soldiers.update(crowd, groups, nav, scratch, squads, tactics, teams, random, hasAmmo, delta, report);
    countDeaths(crowd);
    countMembers(crowd);
}

void SquadCombat::alertGroup(CrowdData& crowd, int group)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group && crowd.kind[i] == UNIT_KIND_ZOMBIE)
        {
            crowd.agent.aggro[i] = 1;
        }
    }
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

int SquadCombat::getBroken(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.broken[static_cast<std::size_t>(group)];
}

int SquadCombat::getContacts(int group) const
{
    if (!hasSquad(group))
    {
        return 0;
    }
    return static_cast<int>(squads[static_cast<std::size_t>(group)].contacts.size());
}

int SquadCombat::getTactic(int group) const
{
    if (!hasSquad(group))
    {
        return SQUAD_ADVANCE;
    }
    return squads[static_cast<std::size_t>(group)].op;
}

int SquadCombat::getPhase(int group) const
{
    if (!hasSquad(group))
    {
        return PHASE_DONE;
    }
    return squads[static_cast<std::size_t>(group)].phase;
}

void SquadCombat::ensureSquads(std::size_t groupCount)
{
    if (squads.size() < groupCount)
    {
        squads.resize(groupCount);
    }
}

void SquadCombat::buildRoster(const CrowdData& crowd, std::size_t groupCount)
{
    scratch.roster.resize(groupCount);
    for (std::vector<int>& members : scratch.roster)
    {
        members.clear();
    }
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] != 0)
        {
            scratch.roster[static_cast<std::size_t>(crowd.group[i])].push_back(static_cast<int>(i));
        }
    }
}

void SquadCombat::resetReport(std::size_t groupCount)
{
    report.deaths.assign(groupCount, 0);
    report.shots.assign(groupCount, 0);
    report.members.assign(groupCount, 0);
    report.broken.assign(groupCount, 0);
}

void SquadCombat::countDeaths(CrowdData& crowd)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const bool fought = scratch.isSoldier[i] != 0 || scratch.isZombie[i] != 0;
        if (!fought || crowd.agent.hp[i] > 0.0f)
        {
            continue;
        }
        const int group = crowd.group[i];
        ++report.deaths[static_cast<std::size_t>(group)];
        if (scratch.isZombie[i] != 0)
        {
            continue;
        }
        // 눈앞에서 본 동료는 크게 흔들리고, 분대원은 무전으로 소식을 듣는다.
        morale.witnessDeath(crowd, scratch, i);
        squads[static_cast<std::size_t>(group)].recentLosses += 1.0f;
        if (radio.isEnabled())
        {
            morale.hearLoss(crowd, scratch, group);
        }
    }
}

void SquadCombat::countMembers(const CrowdData& crowd)
{
    for (std::size_t g = 0; g < scratch.roster.size(); ++g)
    {
        for (const int j : scratch.roster[g])
        {
            const std::size_t i = static_cast<std::size_t>(j);
            if (crowd.agent.hp[i] <= 0.0f)
            {
                continue;
            }
            ++report.members[g];
            if (crowd.agent.broken[i] != 0)
            {
                ++report.broken[g];
            }
        }
    }
}

bool SquadCombat::hasGroup(int group) const
{
    return group >= 0 && group < static_cast<int>(report.deaths.size());
}

bool SquadCombat::hasSquad(int group) const
{
    return group >= 0 && group < static_cast<int>(squads.size());
}

void SquadCombat::callForSupport(CrowdData& crowd, float delta)
{
    for (std::size_t g = 0; g < squads.size(); ++g)
    {
        SquadState& squad = squads[g];
        squad.orderAge += delta;
        squad.callAge += delta;
        const bool contacts = !squad.contacts.empty();
        const bool fresh = contacts && !squad.hadContacts;
        squad.hadContacts = contacts;
        if (!fresh || squad.callAge < SUPPORT_CALL_GAP || g >= scratch.teams.size() || scratch.teams[g].empty())
        {
            continue;
        }
        // 첫 조의 조장이 소대 무전을 맡는다.
        for (const TeamPlan& plan : scratch.teams[g])
        {
            if (plan.leader >= 0)
            {
                crowd.agent.radioTime[static_cast<std::size_t>(plan.leader)] = RADIO_CALL_TIME;
                break;
            }
        }
        squad.callAge = 0.0f;
        radio.callSupport(squads, scratch, g);
    }
}
