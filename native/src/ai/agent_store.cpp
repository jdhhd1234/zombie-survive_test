#include "agent_store.hpp"
#include "combat_tuning.hpp"
#include "crowd_data.hpp"

void AgentStore::push(AgentData& agent, int kind, std::uint32_t uid)
{
    agent.uid.push_back(uid);
    if (kind == UNIT_KIND_ZOMBIE)
    {
        agent.hp.push_back(ZOMBIE_HP);
    }
    else
    {
        agent.hp.push_back(SOLDIER_HP);
    }
    agent.cooldown.push_back(0.0f);
    agent.reload.push_back(0.0f);
    agent.rounds.push_back(MAGAZINE_SIZE);
    agent.stress.push_back(0.0f);
    agent.stagger.push_back(0.0f);
    agent.panic.push_back(0);
    agent.aggro.push_back(0);

    pushSlots(agent.linkUid, LINK_SLOTS, NO_UID);
    pushSlots(agent.linkAge, LINK_SLOTS, 0.0f);
    agent.radio.push_back(0);

    pushSlots(agent.contactUid, CONTACT_SLOTS, NO_UID);
    pushSlots(agent.contactX, CONTACT_SLOTS, 0.0f);
    pushSlots(agent.contactZ, CONTACT_SLOTS, 0.0f);
    pushSlots(agent.contactAge, CONTACT_SLOTS, 0.0f);
    pushSlots(agent.contactHops, CONTACT_SLOTS, std::uint8_t{ 0 });

    agent.intentUid.push_back(NO_UID);
    agent.intentDamage.push_back(0.0f);
    pushSlots(agent.relaySource, RELAY_SLOTS, NO_UID);
    pushSlots(agent.relayUid, RELAY_SLOTS, NO_UID);
    pushSlots(agent.relayDamage, RELAY_SLOTS, 0.0f);

    agent.helpX.push_back(0.0f);
    agent.helpZ.push_back(0.0f);
    agent.helpHops.push_back(0);

    agent.wantCover.push_back(0);
    agent.coverFor.push_back(NO_UID);

    agent.newsId.push_back(0);
    agent.newsHops.push_back(0);

    agent.orderId.push_back(0);
    agent.orderMission.push_back(0);
    agent.orderX.push_back(0.0f);
    agent.orderZ.push_back(0.0f);
    agent.orderScale.push_back(1.0f);
    agent.orderDepth.push_back(1.0f);
    agent.orderBearing.push_back(0.0f);
}

void AgentStore::moveLast(AgentData& agent, std::size_t index)
{
    moveLastTo(agent.uid, index);
    moveLastTo(agent.hp, index);
    moveLastTo(agent.cooldown, index);
    moveLastTo(agent.reload, index);
    moveLastTo(agent.rounds, index);
    moveLastTo(agent.stress, index);
    moveLastTo(agent.stagger, index);
    moveLastTo(agent.panic, index);
    moveLastTo(agent.aggro, index);

    moveLastSlots(agent.linkUid, index, LINK_SLOTS);
    moveLastSlots(agent.linkAge, index, LINK_SLOTS);
    moveLastTo(agent.radio, index);

    moveLastSlots(agent.contactUid, index, CONTACT_SLOTS);
    moveLastSlots(agent.contactX, index, CONTACT_SLOTS);
    moveLastSlots(agent.contactZ, index, CONTACT_SLOTS);
    moveLastSlots(agent.contactAge, index, CONTACT_SLOTS);
    moveLastSlots(agent.contactHops, index, CONTACT_SLOTS);

    moveLastTo(agent.intentUid, index);
    moveLastTo(agent.intentDamage, index);
    moveLastSlots(agent.relaySource, index, RELAY_SLOTS);
    moveLastSlots(agent.relayUid, index, RELAY_SLOTS);
    moveLastSlots(agent.relayDamage, index, RELAY_SLOTS);

    moveLastTo(agent.helpX, index);
    moveLastTo(agent.helpZ, index);
    moveLastTo(agent.helpHops, index);

    moveLastTo(agent.wantCover, index);
    moveLastTo(agent.coverFor, index);

    moveLastTo(agent.newsId, index);
    moveLastTo(agent.newsHops, index);

    moveLastTo(agent.orderId, index);
    moveLastTo(agent.orderMission, index);
    moveLastTo(agent.orderX, index);
    moveLastTo(agent.orderZ, index);
    moveLastTo(agent.orderScale, index);
    moveLastTo(agent.orderDepth, index);
    moveLastTo(agent.orderBearing, index);
}
