#include "squad_combat.hpp"
#include "combat_tuning.hpp"

#include <algorithm>

void SquadCombat::setSeed(int seed)
{
    random.seed(static_cast<std::uint32_t>(seed));
}

void SquadCombat::setNetworkEnabled(bool enabled)
{
    network.setEnabled(enabled);
}

void SquadCombat::setCommandEnabled(bool enabled)
{
    commander.setEnabled(enabled);
}

void SquadCombat::brief(CrowdData& crowd, const GroupData& groups, int group)
{
    commander.brief(crowd, groups, group);
}

int SquadCombat::getMission(int group) const
{
    return commander.getMission(group);
}

float SquadCombat::getOrderReach(int group) const
{
    return commander.getOrderReach(group);
}

void SquadCombat::update(CrowdData& crowd, const GroupData& groups, bool hasAmmo, float delta)
{
    resetReport(groups.targetX.size());
    senses.sense(crowd, scratch);
    network.update(crowd, scratch, delta);
    relay.exchange(crowd, scratch, delta);
    zombies.update(crowd, scratch, delta);
    soldiers.update(crowd, groups, scratch, random, hasAmmo, delta, report);
    countDeaths(crowd);
    network.measure(crowd, scratch, report);
    commander.update(crowd, groups, scratch, report, delta);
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

float SquadCombat::getLinks(int group) const
{
    return perMember(report.linkSum, group);
}

int SquadCombat::getNetworks(int group) const
{
    if (!hasGroup(group))
    {
        return 0;
    }
    return report.networks[group];
}

bool SquadCombat::getHasRadio(int group) const
{
    return hasGroup(group) && report.radio[group] != 0;
}

float SquadCombat::getKnowledge(int group) const
{
    return perMember(report.contactSum, group);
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
    report.linkSum.assign(groupCount, 0);
    report.contactSum.assign(groupCount, 0);
    report.networks.assign(groupCount, 0);
    report.radio.assign(groupCount, 0);
    report.panicking.assign(groupCount, 0);
}

void SquadCombat::countDeaths(CrowdData& crowd)
{
    AgentData& agent = crowd.agent;
    const float radiusSq = FEAR_RADIUS * FEAR_RADIUS;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const bool fought = scratch.isSoldier[i] != 0 || scratch.isZombie[i] != 0;
        if (!fought || agent.hp[i] > 0.0f)
        {
            continue;
        }
        ++report.deaths[crowd.group[i]];
        if (scratch.isZombie[i] != 0)
        {
            continue;
        }

        // 눈앞에서 동료가 쓰러지면 겁에 질린다. 눈으로 보는 것이라 연결과 상관없다.
        scratch.soldierGrid.query(crowd.x[i], crowd.z[i], FEAR_RADIUS, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            const float dx = crowd.x[j] - crowd.x[i];
            const float dz = crowd.z[j] - crowd.z[i];
            if (agent.hp[j] > 0.0f && dx * dx + dz * dz <= radiusSq)
            {
                agent.stress[j] = std::min(STRESS_MAX, agent.stress[j] + STRESS_SEEN_DEATH);
            }
        }

        // 연결된 동료가 전사 소식을 연결망에 퍼뜨린다.
        for (int k = 0; k < LINK_SLOTS; ++k)
        {
            const std::uint32_t uid = agent.linkUid[i * LINK_SLOTS + static_cast<std::size_t>(k)];
            if (uid == NO_UID || uid >= scratch.uidIndex.size() || scratch.uidIndex[uid] < 0)
            {
                continue;
            }
            const std::size_t mate = static_cast<std::size_t>(scratch.uidIndex[uid]);
            if (agent.hp[mate] <= 0.0f)
            {
                continue;
            }
            ++newsCounter;
            agent.newsId[mate] = newsCounter;
            agent.newsHops[mate] = static_cast<std::uint8_t>(NEWS_HOPS);
        }
    }
}

float SquadCombat::perMember(const std::vector<int>& sums, int group) const
{
    if (!hasGroup(group) || report.members[group] == 0)
    {
        return 0.0f;
    }
    return static_cast<float>(sums[group]) / static_cast<float>(report.members[group]);
}

bool SquadCombat::hasGroup(int group) const
{
    return group >= 0 && group < static_cast<int>(report.deaths.size());
}
