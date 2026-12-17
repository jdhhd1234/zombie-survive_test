#include "message_relay.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void MessageRelay::exchange(CrowdData& crowd, CombatScratch& scratch, float delta)
{
    scratch.board = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0)
        {
            continue;
        }
        // 자기 눈으로 보는 것과 기억은 공황 중에도 남는다. 듣는 것만 멈춘다.
        gatherContacts(crowd, scratch, i, delta);
        if (scratch.board.panic[i] != 0)
        {
            crowd.agent.helpHops[i] = 0;
            crowd.agent.coverFor[i] = NO_UID;
            continue;
        }
        hearIntents(crowd, scratch, i);
        hearHelp(crowd, scratch, i);
        hearNews(crowd, scratch, i);
        hearOrders(crowd, scratch, i);
        answerCover(crowd, scratch, i);
    }
}

void MessageRelay::gatherContacts(CrowdData& crowd, CombatScratch& scratch, std::size_t soldier, float delta)
{
    AgentData& agent = crowd.agent;
    const AgentData& board = scratch.board;
    const float selfX = crowd.x[soldier];
    const float selfZ = crowd.z[soldier];
    offers.clear();

    // 직접 본 좀비
    const float sightSq = SIGHT_RANGE * SIGHT_RANGE;
    scratch.zombieGrid.query(selfX, selfZ, SIGHT_RANGE, scratch.nearby);
    for (const int j : scratch.nearby)
    {
        const float dx = crowd.x[j] - selfX;
        const float dz = crowd.z[j] - selfZ;
        if (dx * dx + dz * dz <= sightSq)
        {
            addOffer(agent.uid[j], crowd.x[j], crowd.z[j], 0.0f, 0, selfX, selfZ);
        }
    }

    // 내 기억과 이웃에게 들은 위치
    offerFrom(crowd, scratch, soldier, static_cast<int>(soldier), 0, delta);
    if (board.panic[soldier] == 0)
    {
        collectSenders(crowd, scratch, soldier, false);
        for (const int sender : senders)
        {
            offerFrom(crowd, scratch, soldier, sender, 1, delta);
        }
    }

    // 같은 좀비는 가장 새롭고 가까운 소식 하나만 남기고, 점수가 좋은 순서로 기억한다.
    std::sort(offers.begin(), offers.end(), [](const ContactOffer& a, const ContactOffer& b) {
        if (a.uid != b.uid)
        {
            return a.uid < b.uid;
        }
        return a.score < b.score;
    });
    const auto last = std::unique(offers.begin(), offers.end(), [](const ContactOffer& a, const ContactOffer& b) {
        return a.uid == b.uid;
    });
    offers.erase(last, offers.end());
    std::sort(offers.begin(), offers.end(), [](const ContactOffer& a, const ContactOffer& b) {
        return a.score < b.score;
    });

    for (int k = 0; k < CONTACT_SLOTS; ++k)
    {
        const std::size_t slot = soldier * CONTACT_SLOTS + static_cast<std::size_t>(k);
        agent.contactUid[slot] = NO_UID;
        if (static_cast<std::size_t>(k) >= offers.size())
        {
            continue;
        }
        const ContactOffer& offer = offers[static_cast<std::size_t>(k)];
        agent.contactUid[slot] = offer.uid;
        agent.contactX[slot] = offer.x;
        agent.contactZ[slot] = offer.z;
        agent.contactAge[slot] = offer.age;
        agent.contactHops[slot] = offer.hops;
    }
}

void MessageRelay::offerFrom(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, int sender,
    int extraHops, float delta)
{
    const AgentData& board = scratch.board;
    const std::size_t from = static_cast<std::size_t>(sender);
    for (int k = 0; k < CONTACT_SLOTS; ++k)
    {
        const std::size_t slot = from * CONTACT_SLOTS + static_cast<std::size_t>(k);
        const std::uint32_t uid = board.contactUid[slot];
        if (uid == NO_UID || uid >= scratch.uidIndex.size() || scratch.uidIndex[uid] < 0)
        {
            continue;
        }
        const float age = board.contactAge[slot] + delta;
        const int hops = static_cast<int>(board.contactHops[slot]) + extraHops;
        if (age > CONTACT_MAX_AGE || hops > CONTACT_MAX_HOPS)
        {
            continue;
        }
        addOffer(uid, board.contactX[slot], board.contactZ[slot], age, static_cast<std::uint8_t>(hops),
            crowd.x[soldier], crowd.z[soldier]);
    }
}

void MessageRelay::hearIntents(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier)
{
    AgentData& agent = crowd.agent;
    const AgentData& board = scratch.board;
    for (int k = 0; k < RELAY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * RELAY_SLOTS + static_cast<std::size_t>(k);
        agent.relaySource[slot] = NO_UID;
        agent.relayUid[slot] = NO_UID;
        agent.relayDamage[slot] = 0.0f;

        const std::size_t link = soldier * LINK_SLOTS + static_cast<std::size_t>(k);
        const int j = scratch.partner[link];
        if (j < 0 || scratch.trusted[link] == 0 || board.panic[static_cast<std::size_t>(j)] != 0)
        {
            continue;
        }
        // 이웃이 말한 의도를 받아 두면, 그 이웃의 다른 이웃도 다음 단계에 듣는다.
        const std::size_t from = static_cast<std::size_t>(j);
        agent.relaySource[slot] = board.uid[from];
        agent.relayUid[slot] = board.intentUid[from];
        agent.relayDamage[slot] = board.intentDamage[from];
    }
}

void MessageRelay::hearHelp(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier)
{
    AgentData& agent = crowd.agent;
    const AgentData& board = scratch.board;
    agent.helpHops[soldier] = 0;
    float bestSq = 0.0f;
    collectSenders(crowd, scratch, soldier, false);
    for (const int sender : senders)
    {
        const std::size_t from = static_cast<std::size_t>(sender);
        if (board.helpHops[from] <= 1)
        {
            continue;
        }
        // 여러 요청을 들으면 나와 가장 가까운 요청을 이어서 전한다.
        const float dx = board.helpX[from] - crowd.x[soldier];
        const float dz = board.helpZ[from] - crowd.z[soldier];
        const float distanceSq = dx * dx + dz * dz;
        if (agent.helpHops[soldier] == 0 || distanceSq < bestSq)
        {
            bestSq = distanceSq;
            agent.helpX[soldier] = board.helpX[from];
            agent.helpZ[soldier] = board.helpZ[from];
            agent.helpHops[soldier] = static_cast<std::uint8_t>(board.helpHops[from] - 1);
        }
    }
}

void MessageRelay::hearNews(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier)
{
    AgentData& agent = crowd.agent;
    const AgentData& board = scratch.board;
    collectSenders(crowd, scratch, soldier, false);
    for (const int sender : senders)
    {
        const std::size_t from = static_cast<std::size_t>(sender);
        if (board.newsHops[from] == 0 || board.newsId[from] <= agent.newsId[soldier])
        {
            continue;
        }
        agent.newsId[soldier] = board.newsId[from];
        agent.newsHops[soldier] = static_cast<std::uint8_t>(board.newsHops[from] - 1);
        agent.stress[soldier] = std::min(STRESS_MAX, agent.stress[soldier] + STRESS_NEWS);
    }
}

void MessageRelay::hearOrders(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier)
{
    AgentData& agent = crowd.agent;
    const AgentData& board = scratch.board;
    int best = -1;
    std::uint32_t bestId = agent.orderId[soldier];
    collectSenders(crowd, scratch, soldier, false);
    for (const int sender : senders)
    {
        const std::size_t from = static_cast<std::size_t>(sender);
        if (crowd.group[from] == crowd.group[soldier] && board.orderId[from] > bestId)
        {
            bestId = board.orderId[from];
            best = sender;
        }
    }
    if (best < 0)
    {
        return;
    }
    const std::size_t from = static_cast<std::size_t>(best);
    agent.orderId[soldier] = board.orderId[from];
    agent.orderMission[soldier] = board.orderMission[from];
    agent.orderX[soldier] = board.orderX[from];
    agent.orderZ[soldier] = board.orderZ[from];
    agent.orderScale[soldier] = board.orderScale[from];
    agent.orderDepth[soldier] = board.orderDepth[from];
    agent.orderBearing[soldier] = board.orderBearing[from];
}

void MessageRelay::answerCover(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier)
{
    AgentData& agent = crowd.agent;
    const AgentData& board = scratch.board;
    const bool ready = board.reload[soldier] <= 0.0f && board.rounds[soldier] > COVER_MIN_ROUNDS;

    // 나보다 탄이 적은 동료만 맡는다. 그래서 함께 탄창을 비운 분대도 재장전 시점이 차례로 갈린다.
    // 맡은 동료가 아직 엄호를 원하고, 아직 연결돼 있을 때만 계속 맡는다.
    const std::uint32_t current = agent.coverFor[soldier];
    agent.coverFor[soldier] = NO_UID;
    if (!ready)
    {
        return;
    }
    collectSenders(crowd, scratch, soldier, true);
    for (const int sender : senders)
    {
        const std::size_t from = static_cast<std::size_t>(sender);
        if (board.wantCover[from] != 0 && board.rounds[from] < board.rounds[soldier] && board.uid[from] == current)
        {
            agent.coverFor[soldier] = current;
            return;
        }
    }
    for (const int sender : senders)
    {
        const std::size_t from = static_cast<std::size_t>(sender);
        if (board.wantCover[from] != 0 && board.rounds[from] < board.rounds[soldier])
        {
            agent.coverFor[soldier] = board.uid[from];
            return;
        }
    }
}

void MessageRelay::collectSenders(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
    bool trustedOnly)
{
    const AgentData& board = scratch.board;
    senders.clear();
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        const std::size_t link = soldier * LINK_SLOTS + static_cast<std::size_t>(k);
        const int j = scratch.partner[link];
        if (j < 0 || board.panic[static_cast<std::size_t>(j)] != 0)
        {
            continue;
        }
        if (trustedOnly && scratch.trusted[link] == 0)
        {
            continue;
        }
        senders.push_back(j);
    }

    // 무전은 멀리 있는 다른 분대와 위치, 지원 요청, 소식을 나눈다. 의도와 엄호는 나누지 않는다.
    if (trustedOnly || board.radio[soldier] == 0)
    {
        return;
    }
    const float rangeSq = RADIO_RANGE * RADIO_RANGE;
    for (const int h : scratch.radioHolders)
    {
        const std::size_t other = static_cast<std::size_t>(h);
        const float dx = crowd.x[other] - crowd.x[soldier];
        const float dz = crowd.z[other] - crowd.z[soldier];
        if (other != soldier && dx * dx + dz * dz <= rangeSq)
        {
            senders.push_back(h);
        }
    }
}

void MessageRelay::addOffer(std::uint32_t uid, float x, float z, float age, std::uint8_t hops, float selfX,
    float selfZ)
{
    const float dx = x - selfX;
    const float dz = z - selfZ;
    const float score = std::sqrt(dx * dx + dz * dz) + age * CONTACT_AGE_COST + static_cast<float>(hops) * 0.5f;
    offers.push_back(ContactOffer{ score, uid, x, z, age, hops });
}
