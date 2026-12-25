#pragma once

#include "ai/agent_store.hpp"
#include "ai/cohesion_data.hpp"
#include "body_collider.hpp"
#include "crowd_data.hpp"
#include "flow_fields.hpp"
#include "nav_world.hpp"

// 무리 단위로 유닛을 만들고, 없애고, 목표 지점까지 이동시킨다.
class CrowdMover
{
public:
    void addUnits(CrowdData& crowd, GroupData& groups, int kind, int group, float centerX, float centerZ, int count);
    int removeUnits(CrowdData& crowd, GroupData& groups, int group, int count);
    // 무리의 보통 좀비 count마리를 특수 좀비로 바꾼다. 무리 크기는 그대로다.
    int mutate(CrowdData& crowd, int group, int kind, int count);
    void setTarget(GroupData& groups, int group, float x, float z);
    // 무리의 병사들이 싸우다가도 새 목표로 먼저 움직이게 한다.
    void startOrder(CrowdData& crowd, int group);
    void setFormation(GroupData& groups, int group, float speed, float spacing, bool scatter);
    void setSkill(GroupData& groups, int group, float skill);
    void regroup(CrowdData& crowd, const GroupData& groups, int group);
    // 전투에서 hp가 0 이하가 된 유닛을 지운다. 남은 동료는 빈자리를 그대로 둔다.
    void removeDead(CrowdData& crowd);
    void update(CrowdData& crowd, const GroupData& groups, const CohesionData& cohesion, const BodyCollider& bodies,
        NavWorld& nav, float delta, Profiler& profiler);

    int countGroup(const CrowdData& crowd, int group) const;
    bool isMoving(const CrowdData& crowd, const GroupData& groups, const BodyCollider& bodies, const NavWorld& nav,
        int group) const;
    bool findCenter(const CrowdData& crowd, int group, float& centerX, float& centerZ) const;

private:
    void ensureGroup(GroupData& groups, int group);
    void arrange(CrowdData& crowd, const GroupData& groups, int group);
    void eraseAt(CrowdData& crowd, std::size_t index);
    // 땅의 장애물과 길을 무시하고 지붕 위로 날아간다.
    void fly(CrowdData& crowd, const NavWorld& nav, std::size_t i, float goalX, float goalZ, float speed,
        float delta) const;
    // 목표로 가는 다음 지점. 막혀 있으면 경로를 만들고 그 경로의 다음 점을 준다.
    void steer(CrowdData& crowd, const CohesionData& cohesion, NavWorld& nav, std::size_t i, float goalX, float goalZ,
        int& plans, float& stepX, float& stepZ, Profiler& profiler);
    // 좀비용 steer. 같은 곳으로 가는 좀비끼리 흐름장을 나눠 쓰고, 목적지 앞에서만 저마다 길을 찾는다.
    void steerByFlow(CrowdData& crowd, NavWorld& nav, std::size_t i, float goalX, float goalZ, int& plans,
        float& stepX, float& stepZ, Profiler& profiler);
    // 경로의 at번째 점을 팀 대형의 내 자리만큼 옆으로 옮긴다. 그 자리로 갈 수 없으면 원래 점을 쓴다.
    void shiftToLane(const CrowdData& crowd, const CohesionData& cohesion, const NavWorld& nav, std::size_t i, int at,
        float& pointX, float& pointZ) const;

    // 순서는 의미가 없으므로 마지막 값을 빈자리로 옮긴다.
    template <typename T>
    void moveLastTo(std::vector<T>& values, std::size_t index)
    {
        values[index] = values.back();
        values.pop_back();
    }
    float hashUnit(int a, int b) const;

    AgentStore agents;
    FlowFields flows;
    std::uint32_t tick = 0;
};
