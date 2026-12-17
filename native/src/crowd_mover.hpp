#pragma once

#include "crowd_data.hpp"

// 무리 단위로 유닛을 만들고, 없애고, 목표 지점까지 이동시킨다.
class CrowdMover
{
public:
    void addUnits(CrowdData& crowd, GroupData& groups, int kind, int group, float centerX, float centerZ, int count);
    int removeUnits(CrowdData& crowd, GroupData& groups, int group, int count);
    void setTarget(GroupData& groups, int group, float x, float z);
    void setFormation(GroupData& groups, int group, float speed, float spacing, bool scatter);
    void update(CrowdData& crowd, const GroupData& groups, float delta);

    int countGroup(const CrowdData& crowd, int group) const;
    bool isMoving(const CrowdData& crowd, const GroupData& groups, int group) const;
    bool findCenter(const CrowdData& crowd, int group, float& centerX, float& centerZ) const;

private:
    void ensureGroup(GroupData& groups, int group);
    void arrange(CrowdData& crowd, const GroupData& groups, int group);
    void eraseAt(CrowdData& crowd, std::size_t index);
    float hashUnit(int a, int b) const;
};
