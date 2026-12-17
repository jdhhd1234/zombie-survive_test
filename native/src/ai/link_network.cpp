#include "link_network.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void LinkNetwork::setEnabled(bool value)
{
    enabled = value;
}

void LinkNetwork::update(CrowdData& crowd, CombatScratch& scratch, float delta)
{
    pruneLinks(crowd, scratch, delta);
    formLinks(crowd, scratch);
    resolvePartners(crowd, scratch);
    handRadios(crowd, scratch, delta);
}

void LinkNetwork::pruneLinks(CrowdData& crowd, const CombatScratch& scratch, float delta)
{
    AgentData& agent = crowd.agent;
    const float keepSq = VOICE_KEEP * VOICE_KEEP;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0)
        {
            continue;
        }
        for (int k = 0; k < LINK_SLOTS; ++k)
        {
            const std::size_t slot = i * LINK_SLOTS + static_cast<std::size_t>(k);
            const std::uint32_t uid = agent.linkUid[slot];
            if (uid == NO_UID)
            {
                continue;
            }
            // 상대가 죽었거나, 멀어졌거나, 통신이 꺼지면 연결이 끊긴다.
            // 거리 조건은 양쪽이 같으므로 상대 쪽 연결도 같은 단계에 끊긴다.
            const int j = scratch.uidIndex[uid];
            bool keep = enabled && j >= 0;
            if (keep)
            {
                keep = scratch.isSoldier[j] != 0 && distanceSq(crowd, i, static_cast<std::size_t>(j)) <= keepSq;
            }
            if (!keep)
            {
                agent.linkUid[slot] = NO_UID;
                agent.linkAge[slot] = 0.0f;
                continue;
            }
            agent.linkAge[slot] += delta;
        }
    }
}

void LinkNetwork::formLinks(CrowdData& crowd, CombatScratch& scratch)
{
    if (!enabled)
    {
        return;
    }
    AgentData& agent = crowd.agent;
    const float rangeSq = VOICE_RANGE * VOICE_RANGE;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 공황에 빠진 병사는 새로 말을 걸지도, 받지도 않는다.
        if (scratch.isSoldier[i] == 0 || agent.panic[i] != 0 || !hasFreeSlot(agent, i))
        {
            continue;
        }

        candidates.clear();
        scratch.soldierGrid.query(crowd.x[i], crowd.z[i], VOICE_RANGE, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            const std::size_t other = static_cast<std::size_t>(j);
            if (other == i || agent.panic[other] != 0 || isLinked(agent, i, agent.uid[other]))
            {
                continue;
            }
            const float d2 = distanceSq(crowd, i, other);
            if (d2 > rangeSq)
            {
                continue;
            }
            float score = std::sqrt(d2);
            if (crowd.group[other] != crowd.group[i])
            {
                score += STRANGER_COST;
            }
            candidates.emplace_back(score, j);
        }
        std::sort(candidates.begin(), candidates.end());

        for (const std::pair<float, int>& candidate : candidates)
        {
            if (!hasFreeSlot(agent, i))
            {
                break;
            }
            const std::size_t other = static_cast<std::size_t>(candidate.second);
            if (hasFreeSlot(agent, other))
            {
                addLink(agent, i, other);
            }
        }
    }
}

void LinkNetwork::resolvePartners(const CrowdData& crowd, CombatScratch& scratch)
{
    const AgentData& agent = crowd.agent;
    scratch.partner.assign(crowd.x.size() * LINK_SLOTS, -1);
    scratch.trusted.assign(crowd.x.size() * LINK_SLOTS, 0);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0)
        {
            continue;
        }
        for (int k = 0; k < LINK_SLOTS; ++k)
        {
            const std::size_t slot = i * LINK_SLOTS + static_cast<std::size_t>(k);
            if (agent.linkUid[slot] == NO_UID)
            {
                continue;
            }
            const int j = scratch.uidIndex[agent.linkUid[slot]];
            scratch.partner[slot] = j;
            // 같은 분대원은 바로 협조하고, 다른 분대원과는 함께 지낸 시간이 필요하다.
            const bool squadmate = crowd.group[static_cast<std::size_t>(j)] == crowd.group[i];
            if (squadmate || agent.linkAge[slot] >= TRUST_TIME)
            {
                scratch.trusted[slot] = 1;
            }
        }
    }
}

void LinkNetwork::handRadios(CrowdData& crowd, CombatScratch& scratch, float delta)
{
    AgentData& agent = crowd.agent;
    int groupCount = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] != 0)
        {
            groupCount = std::max(groupCount, crowd.group[i] + 1);
        }
    }
    const std::size_t groups = static_cast<std::size_t>(groupCount);
    if (radioMissing.size() < groups)
    {
        radioMissing.resize(groups, 0.0f);
        radioIssued.resize(groups, 0);
    }

    // 무리마다 무전기를 가진 병사와, 무전기를 주울 병사(연결이 가장 많은 병사)를 찾는다.
    std::vector<int> holder(groups, -1);
    std::vector<int> heir(groups, -1);
    std::vector<int> heirLinks(groups, -1);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0)
        {
            continue;
        }
        const std::size_t g = static_cast<std::size_t>(crowd.group[i]);
        // 공황에 빠진 무전병은 무전기를 놓는다. 침착한 병사가 주울 때까지 분대는 지휘와 끊긴다.
        if (agent.radio[i] != 0 && agent.panic[i] != 0)
        {
            agent.radio[i] = 0;
        }
        if (agent.radio[i] != 0)
        {
            holder[g] = static_cast<int>(i);
        }
        if (agent.panic[i] != 0)
        {
            continue;
        }
        int links = 0;
        for (int k = 0; k < LINK_SLOTS; ++k)
        {
            if (scratch.partner[i * LINK_SLOTS + static_cast<std::size_t>(k)] >= 0)
            {
                ++links;
            }
        }
        // 연결 수가 같으면 나중 병사가 받는다(임의 규칙).
        if (links >= heirLinks[g])
        {
            heirLinks[g] = links;
            heir[g] = static_cast<int>(i);
        }
    }

    scratch.radioHolders.clear();
    for (std::size_t g = 0; g < groups; ++g)
    {
        if (holder[g] < 0 && heir[g] >= 0)
        {
            // 처음에는 바로 나눠 준다. 무전병이 쓰러지면 누군가 주울 때까지 무전이 끊긴다.
            radioMissing[g] += delta;
            if (radioIssued[g] == 0 || radioMissing[g] >= RADIO_PICKUP_TIME)
            {
                holder[g] = heir[g];
                agent.radio[static_cast<std::size_t>(heir[g])] = 1;
                radioIssued[g] = 1;
            }
        }
        if (holder[g] < 0)
        {
            continue;
        }
        radioMissing[g] = 0.0f;
        const std::size_t h = static_cast<std::size_t>(holder[g]);
        if (enabled && agent.panic[h] == 0)
        {
            scratch.radioHolders.push_back(holder[g]);
        }
    }
}

void LinkNetwork::measure(const CrowdData& crowd, CombatScratch& scratch, CombatReport& report)
{
    const AgentData& agent = crowd.agent;
    scratch.component.assign(crowd.x.size(), -1);
    int components = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const bool talking = scratch.isSoldier[i] != 0 && agent.hp[i] > 0.0f && agent.panic[i] == 0;
        if (talking && scratch.component[i] < 0)
        {
            markComponent(crowd, scratch, static_cast<int>(i), components);
            ++components;
        }
    }

    groupComponents.clear();
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0 || agent.hp[i] <= 0.0f)
        {
            continue;
        }
        const int g = crowd.group[i];
        ++report.members[g];
        report.panicking[g] += agent.panic[i];
        if (enabled)
        {
            report.radio[g] = std::max(report.radio[g], static_cast<int>(agent.radio[i]));
        }
        for (int k = 0; k < LINK_SLOTS; ++k)
        {
            if (scratch.partner[i * LINK_SLOTS + static_cast<std::size_t>(k)] >= 0)
            {
                ++report.linkSum[g];
            }
        }
        for (int k = 0; k < CONTACT_SLOTS; ++k)
        {
            if (agent.contactUid[i * CONTACT_SLOTS + static_cast<std::size_t>(k)] != NO_UID)
            {
                ++report.contactSum[g];
            }
        }
        if (scratch.component[i] >= 0)
        {
            groupComponents.emplace_back(g, scratch.component[i]);
        }
    }

    std::sort(groupComponents.begin(), groupComponents.end());
    const auto last = std::unique(groupComponents.begin(), groupComponents.end());
    for (auto it = groupComponents.begin(); it != last; ++it)
    {
        ++report.networks[it->first];
    }
}

void LinkNetwork::markComponent(const CrowdData& crowd, CombatScratch& scratch, int start, int id)
{
    const AgentData& agent = crowd.agent;
    scratch.queue.clear();
    scratch.queue.push_back(start);
    scratch.component[static_cast<std::size_t>(start)] = id;
    for (std::size_t head = 0; head < scratch.queue.size(); ++head)
    {
        const std::size_t i = static_cast<std::size_t>(scratch.queue[head]);
        for (int k = 0; k < LINK_SLOTS; ++k)
        {
            const int j = scratch.partner[i * LINK_SLOTS + static_cast<std::size_t>(k)];
            if (j < 0 || scratch.component[static_cast<std::size_t>(j)] >= 0)
            {
                continue;
            }
            const std::size_t other = static_cast<std::size_t>(j);
            if (agent.hp[other] <= 0.0f || agent.panic[other] != 0)
            {
                continue;
            }
            scratch.component[other] = id;
            scratch.queue.push_back(j);
        }

        // 무전기 병사끼리는 멀리 떨어져 있어도 이어져 있다.
        if (agent.radio[i] == 0)
        {
            continue;
        }
        for (const int h : scratch.radioHolders)
        {
            const std::size_t other = static_cast<std::size_t>(h);
            const bool reachable = distanceSq(crowd, i, other) <= RADIO_RANGE * RADIO_RANGE;
            if (scratch.component[other] < 0 && agent.hp[other] > 0.0f && reachable)
            {
                scratch.component[other] = id;
                scratch.queue.push_back(h);
            }
        }
    }
}

bool LinkNetwork::hasFreeSlot(const AgentData& agent, std::size_t unit) const
{
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        if (agent.linkUid[unit * LINK_SLOTS + static_cast<std::size_t>(k)] == NO_UID)
        {
            return true;
        }
    }
    return false;
}

bool LinkNetwork::isLinked(const AgentData& agent, std::size_t unit, std::uint32_t uid) const
{
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        if (agent.linkUid[unit * LINK_SLOTS + static_cast<std::size_t>(k)] == uid)
        {
            return true;
        }
    }
    return false;
}

void LinkNetwork::addLink(AgentData& agent, std::size_t a, std::size_t b)
{
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        const std::size_t slot = a * LINK_SLOTS + static_cast<std::size_t>(k);
        if (agent.linkUid[slot] == NO_UID)
        {
            agent.linkUid[slot] = agent.uid[b];
            agent.linkAge[slot] = 0.0f;
            break;
        }
    }
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        const std::size_t slot = b * LINK_SLOTS + static_cast<std::size_t>(k);
        if (agent.linkUid[slot] == NO_UID)
        {
            agent.linkUid[slot] = agent.uid[a];
            agent.linkAge[slot] = 0.0f;
            break;
        }
    }
}

float LinkNetwork::distanceSq(const CrowdData& crowd, std::size_t a, std::size_t b) const
{
    const float dx = crowd.x[a] - crowd.x[b];
    const float dz = crowd.z[a] - crowd.z[b];
    return dx * dx + dz * dz;
}
