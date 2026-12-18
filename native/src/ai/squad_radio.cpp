#include "squad_radio.hpp"
#include "agent_data.hpp"
#include "combat_tuning.hpp"

void SquadRadio::setEnabled(bool value)
{
    enabled = value;
}

bool SquadRadio::isEnabled() const
{
    return enabled;
}

void SquadRadio::report(SquadState& squad, std::uint32_t uid, float x, float z)
{
    if (!enabled)
    {
        return;
    }
    for (PendingReport& waiting : squad.pending)
    {
        if (waiting.uid == uid)
        {
            waiting.x = x;
            waiting.z = z;
            return;
        }
    }
    const float repeatSq = REPORT_REPEAT_GAP * REPORT_REPEAT_GAP;
    for (const SquadContact& contact : squad.contacts)
    {
        const float dx = contact.x - x;
        const float dz = contact.z - z;
        if (contact.uid == uid && contact.age < REPORT_INTERVAL && dx * dx + dz * dz < repeatSq)
        {
            return;
        }
    }
    squad.pending.push_back(PendingReport{ uid, x, z, RADIO_DELAY });
}

void SquadRadio::update(std::vector<SquadState>& squads, const CombatScratch& scratch, float delta)
{
    for (SquadState& squad : squads)
    {
        for (SquadContact& contact : squad.contacts)
        {
            contact.age += delta;
        }
        // 오래 갱신되지 않았거나 쓰러진 좀비는 지운다.
        std::size_t kept = 0;
        for (std::size_t k = 0; k < squad.contacts.size(); ++k)
        {
            const SquadContact& contact = squad.contacts[k];
            if (contact.age <= CONTACT_FORGET && !isGone(scratch, contact.uid))
            {
                squad.contacts[kept] = contact;
                ++kept;
            }
        }
        squad.contacts.resize(kept);

        kept = 0;
        for (std::size_t k = 0; k < squad.pending.size(); ++k)
        {
            PendingReport waiting = squad.pending[k];
            waiting.delay -= delta;
            if (waiting.delay <= 0.0f)
            {
                deliver(squad, waiting);
                continue;
            }
            squad.pending[kept] = waiting;
            ++kept;
        }
        squad.pending.resize(kept);
    }
}

void SquadRadio::deliver(SquadState& squad, const PendingReport& report)
{
    for (SquadContact& contact : squad.contacts)
    {
        if (contact.uid == report.uid)
        {
            contact.x = report.x;
            contact.z = report.z;
            // 지연된 만큼 이미 묵은 관측이다.
            contact.age = RADIO_DELAY;
            return;
        }
    }
    const SquadContact fresh{ report.uid, report.x, report.z, RADIO_DELAY };
    if (static_cast<int>(squad.contacts.size()) < SQUAD_CONTACT_CAP)
    {
        squad.contacts.push_back(fresh);
        return;
    }
    std::size_t oldest = 0;
    for (std::size_t k = 1; k < squad.contacts.size(); ++k)
    {
        if (squad.contacts[k].age > squad.contacts[oldest].age)
        {
            oldest = k;
        }
    }
    squad.contacts[oldest] = fresh;
}

bool SquadRadio::isGone(const CombatScratch& scratch, std::uint32_t uid) const
{
    return uid == NO_UID || uid >= scratch.uidIndex.size() || scratch.uidIndex[uid] < 0;
}

void SquadRadio::callSupport(std::vector<SquadState>& squads, const CombatScratch& scratch, std::size_t caller)
{
    const SquadState& source = squads[caller];
    const float rangeSq = SUPPORT_CALL_RANGE * SUPPORT_CALL_RANGE;
    for (std::size_t g = 0; g < squads.size(); ++g)
    {
        if (g == caller || g >= scratch.roster.size() || scratch.roster[g].empty())
        {
            continue;
        }
        SquadState& other = squads[g];
        const float dx = other.centerX - source.centerX;
        const float dz = other.centerZ - source.centerZ;
        if (dx * dx + dz * dz > rangeSq)
        {
            continue;
        }
        for (const SquadContact& contact : source.contacts)
        {
            report(other, contact.uid, contact.x, contact.z);
        }
    }
}
