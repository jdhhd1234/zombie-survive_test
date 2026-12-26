#pragma once

#include "corpse_data.hpp"
#include "ragdoll_solver.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

// 시체의 자리와 래그돌을 GDScript(CorpseView)에 연결한다. 유닛에 부딪힌 시체만 래그돌이 되고
// 멎으면 잠든다. 차량 앞에 쌓인 시체 수도 센다. 그리기는 GDScript가 한다.
class CorpseSystem : public godot::RefCounted
{
    GDCLASS(CorpseSystem, godot::RefCounted)

public:
    void setup(int capacity, int ragdolls);
    // parts는 본마다 몸의 부분(PART_*), rest는 원래 자세의 관절 DOLL_JOINTS개
    void setRig(const godot::PackedInt32Array& parts, const godot::PackedVector3Array& rest);
    // 동작 프레임마다 질점 DOLL_POINTS개의 자리
    void setPoses(const godot::PackedVector3Array& points, int firstFrame);

    void place(int slot, const godot::Transform3D& transform, int frame, bool flat);
    // pushers는 유닛마다 PUSHER_FIELDS개다.
    void step(float delta, const godot::PackedFloat32Array& pushers);
    // 유닛마다 (앞, 뒤)에 쌓인 시체 수
    godot::PackedInt32Array getLoads() const;
    int getAwakeCount() const;
    godot::Vector3 getPosition(int slot) const;

    // 아래 take 함수들은 마지막으로 부른 뒤의 것만 돌려준다. 래그돌이 된 시체 번호
    godot::PackedInt32Array takeAwakened();
    // 래그돌 자리를 내준 시체마다 번호, x, z, 방향
    godot::PackedFloat32Array takeReturned();
    // 차에 깔려 납작해진 시체 번호
    godot::PackedInt32Array takeFlattened();
    // 래그돌이 움직였는지. 물으면 지워진다.
    bool takeMoved();
    // 래그돌마다 한 줄, 본마다 텍셀 셋인 FORMAT_RGBAF 그림. 빈 줄은 0이다.
    godot::PackedByteArray getBones() const;

protected:
    static void _bind_methods();

private:
    void contact(const Pusher& pusher);
    void countLoads(const std::vector<Pusher>& pushers);
    int findRow();
    void freeRow(std::size_t row);
    bool slips(int slot);

    std::vector<CorpseSlot> slots;
    std::vector<Ragdoll> dolls;
    std::vector<int> loads;
    std::vector<int> awakened;
    std::vector<int> flattened;
    std::vector<float> returned;
    DollRig rig;
    RagdollSolver solver;
    float pending = 0.0f; // 아직 계산하지 않은 시간
    std::uint32_t luck = 1;
    bool moved = false;
};
