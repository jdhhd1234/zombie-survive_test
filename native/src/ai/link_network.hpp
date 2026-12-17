#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"

#include <utility>

// 병사 사이의 연결을 맺고, 유지하고, 끊는다. 무전기를 주고받아 분대 사이를 잇는다.
// 연결은 거리만으로 정해지지 않는다. 한 병사가 대화할 수 있는 상대는 LINK_SLOTS명뿐이고,
// 이미 맺은 연결과 같은 분대원을 먼저 고른다. 그래서 빽빽하게 모여도 연결망은 성글 수 있다.
class LinkNetwork
{
public:
    // 끄면 모든 연결과 무전이 끊긴다. 연결망의 효과를 비교할 때 쓴다.
    void setEnabled(bool value);
    void update(CrowdData& crowd, CombatScratch& scratch, float delta);
    void measure(const CrowdData& crowd, CombatScratch& scratch, CombatReport& report);

private:
    void pruneLinks(CrowdData& crowd, const CombatScratch& scratch, float delta);
    void formLinks(CrowdData& crowd, CombatScratch& scratch);
    void resolvePartners(const CrowdData& crowd, CombatScratch& scratch);
    void handRadios(CrowdData& crowd, CombatScratch& scratch, float delta);
    void markComponent(const CrowdData& crowd, CombatScratch& scratch, int start, int id);

    bool hasFreeSlot(const AgentData& agent, std::size_t unit) const;
    bool isLinked(const AgentData& agent, std::size_t unit, std::uint32_t uid) const;
    void addLink(AgentData& agent, std::size_t a, std::size_t b);
    float distanceSq(const CrowdData& crowd, std::size_t a, std::size_t b) const;

    bool enabled = true;
    std::vector<float> radioMissing;      // 무리별로 무전기 없이 지난 시간
    std::vector<std::uint8_t> radioIssued; // 무리별로 처음 무전기를 받았는지
    std::vector<std::pair<float, int>> candidates;
    std::vector<std::pair<int, int>> groupComponents;
};
