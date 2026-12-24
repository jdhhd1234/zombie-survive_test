#pragma once

#include "ruin_data.hpp"
#include "ruin_debris.hpp"
#include "ruin_framer.hpp"
#include "ruin_ground.hpp"
#include "ruin_mesher.hpp"
#include "ruin_solver.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

// 건물 붕괴를 GDScript에 연결한다. 뼈대는 RuinFramer, 메시는 RuinMesher, 피해와 하중은 RuinSolver,
// 떨어지는 잔해는 RuinDebris, 1층 장애물은 RuinGround가 맡는다.
// 그리기, 먼지, 소리는 GDScript(RuinView)가 한다.
class RuinSystem : public godot::RefCounted
{
    GDCLASS(RuinSystem, godot::RefCounted)

public:
    // surfaces는 Mesh.surface_get_arrays 결과의 배열이다. 모델 번호를 돌려준다.
    int addModel(const godot::Array& surfaces);
    // 덩어리 번호를 CUSTOM0에 담은 메시 배열. 원본 표면 다음의 마지막 표면은 콘크리트 속살이다.
    godot::Array getModelArrays(int model, int surface) const;

    // 부술 수 있는 물체를 등록하고 번호를 돌려준다. bounds는 모델 좌표의 크기다.
    int addSite(const godot::Transform3D& placement, const godot::AABB& bounds, float toughness);
    // 폭발이 닿는, 아직 서 있는 물체들
    godot::PackedInt32Array findSites(const godot::Vector3& at, float radius) const;
    bool hasBody(int site) const;
    // 처음 맞은 건물에 부재 상태를 만든다.
    void attachBody(int site, int model);
    void hitSite(int site, const godot::Vector3& at, float radius, float damage);
    // 무너졌거나 폭발해서 더는 부술 것이 없다.
    void removeSite(int site);

    void step(float delta);
    // 아래 take 함수들은 마지막으로 부른 뒤의 것만 돌려준다. 모습이 바뀐 건물들
    godot::PackedInt32Array takeChanged();
    // 절반 넘게 무너진 건물들
    godot::PackedInt32Array takeCollapsed();
    // 잔해가 멎어 1층의 장애물을 다시 그려야 하는 건물들
    godot::PackedInt32Array takeGroundChanged();
    // 세게 부딪힌 자리마다 세계 좌표 x, y, z와 세기
    godot::PackedFloat32Array takeImpacts();
    // 덩어리마다 텍셀 둘(자리 xyz와 내구도, 회전)을 담은 FORMAT_RGBAF 그림. 가로 STATE_WIDTH칸
    godot::PackedByteArray getState(int site) const;
    // 1층에서 길을 막는 상자마다 x, z, 폭 x, 폭 z, 회전, 높이
    godot::PackedFloat32Array getGroundBoxes(int site) const;
    // 1이면 멀쩡하고 0이면 다 무너졌다.
    float getHealth(int site) const;

protected:
    static void _bind_methods();

private:
    bool isSite(int site) const;
    bool stepSite(int site, float delta);
    void addImpacts(const RuinSite& site, const std::vector<RuinImpact>& hits);
    godot::PackedInt32Array take(std::vector<int>& list) const;

    std::vector<RuinModel> models;
    std::vector<RuinSite> sites;
    std::vector<int> active; // 피로가 쌓이거나 잔해가 떨어지는 건물
    std::vector<int> changed;
    std::vector<int> collapsed;
    std::vector<int> ground;
    std::vector<float> impacts;
    RuinFramer framer;
    RuinMesher mesher;
    RuinSolver solver;
    RuinDebris debris;
    RuinGround groundFinder;
};
