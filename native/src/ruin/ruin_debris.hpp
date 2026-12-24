#pragma once

#include "ruin_data.hpp"

#include <vector>

// 받침을 잃은 부재를 떨어뜨린다. 덩어리는 아래 슬래브를 때리거나 땅에 눕혀 쌓인다.
class RuinDebris
{
public:
    void begin(const RuinModel& model, RuinBody& body) const;
    void release(const RuinModel& model, RuinBody& body, const std::vector<RuinRelease>& released) const;
    // 덩어리를 움직이고 세게 부딪힌 자리를 impacts에 더한다.
    void step(const RuinModel& model, RuinBody& body, float delta, std::vector<RuinImpact>& impacts) const;

private:
    void drop(const RuinModel& model, RuinBody& body, int piece, const RuinRelease& cause) const;
    void hang(const RuinModel& model, RuinBody& body, const RuinRelease& cause) const;
    // 슬래브 위에 얹혀 있던 잔해를 다시 떨어뜨린다.
    void spill(RuinBody& body, int slab) const;
    void fall(const RuinModel& model, RuinBody& body, int piece, float delta, std::vector<RuinImpact>& impacts) const;
    void settle(RuinChunk& chunk, float delta) const;
    // 덩어리를 받을 가장 높은 슬래브. 없으면 -1이고 땅에 떨어진다.
    int findFloor(const RuinFrame& frame, const RuinBody& body, const godot::Vector3& at, float bottom) const;
    float floorTop(const RuinFrame& frame, const RuinBody& body, int slab) const;
    int pileCell(const RuinFrame& frame, const RuinBody& body, float x, float z) const;
    // 높은 더미에 떨어진 덩어리가 낮은 이웃 칸으로 굴러 내린 자리
    int rollDown(const RuinBody& body, int cell) const;
    godot::Quaternion layFlat(const godot::Vector3& half, int piece) const;
    float pieceWeight(const RuinModel& model, int piece) const;
    float jitter(int seed) const;
};
