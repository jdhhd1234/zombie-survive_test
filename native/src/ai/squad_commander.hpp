#pragma once

#include "combat_data.hpp"
#include "command_data.hpp"
#include "crowd_data.hpp"

// 분대 지휘 AI. 플레이어 명령(GroupData 목표 지점)을 받아 분대의 공통 임무를 정한다.
// 지휘 AI는 병사를 직접 움직이지 않는다. 무전기 병사와 이어진 병사들의 보고(접촉)만 보고 판단한다.
// 명령은 무전기 병사에게 전하고, 병사들이 연결망으로 서로 전한다. 끊긴 병사는 옛 명령대로 움직인다.
class SquadCommander
{
public:
    void setEnabled(bool value);
    // 플레이어의 새 명령. 작전 브리핑이므로 분대원 모두가 바로 안다.
    void brief(CrowdData& crowd, const GroupData& groups, int group);
    void update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
        const CombatReport& report, float delta);

    int getMission(int group) const;
    float getOrderReach(int group) const;

private:
    void ensureGroup(std::size_t groupCount);
    bool assess(const CrowdData& crowd, const CombatScratch& scratch, int holder, CommandPicture& picture);
    void decide(const GroupData& groups, const CombatReport& report, int group, const CommandPicture& picture);
    void deployLine(const GroupData& groups, int group, const CommandPicture& picture);
    void setMission(int group, std::uint8_t mission, float x, float z);
    void writeOrder(AgentData& agent, std::size_t unit, int group);
    void measureReach(const CrowdData& crowd, const CombatScratch& scratch, const CombatReport& report);

    bool enabled = true;
    CommandData command;
    std::vector<int> seen; // 좀비별로 이번 판단에서 이미 센 표시
    int stamp = 0;
    std::vector<int> reached;
};
