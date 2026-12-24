#pragma once

#include "ruin_data.hpp"
#include "ruin_mesher.hpp"
#include "ruin_solver.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

// 건물 붕괴를 GDScript에 연결한다. 나누기는 RuinMesher, 피해와 피로는 RuinSolver가 맡는다.
// 그리기, 먼지, 소리는 GDScript(RuinView)가 한다.
class RuinSystem : public godot::RefCounted
{
    GDCLASS(RuinSystem, godot::RefCounted)

public:
    // surfaces는 Mesh.surface_get_arrays 결과의 배열이다. 모델 번호를 돌려준다.
    int addModel(const godot::Array& surfaces);
    // 폴리곤 번호를 CUSTOM0에 담은 메시 배열
    godot::Array getModelArrays(int model, int surface) const;
    int getTriangleCount(int model) const;

    // 부술 수 있는 물체를 등록하고 번호를 돌려준다. bounds는 모델 좌표의 크기다.
    int addSite(const godot::Transform3D& placement, const godot::AABB& bounds, float toughness);
    // 폭발이 닿는, 아직 서 있는 물체들
    godot::PackedInt32Array findSites(const godot::Vector3& at, float radius) const;
    bool hasBody(int site) const;
    // 처음 맞은 건물에 폴리곤 상태를 만든다.
    void attachBody(int site, int model);
    void hitSite(int site, const godot::Vector3& at, float radius, float damage);
    // 무너졌거나 폭발해서 더는 부술 것이 없다.
    void removeSite(int site);

    void step(float delta);
    float getClock() const;
    // 마지막으로 부른 뒤에 상태가 바뀐 건물들
    godot::PackedInt32Array takeChanged();
    // 마지막으로 부른 뒤에 무너지기 시작한 건물들
    godot::PackedInt32Array takeCollapsed();
    // 폴리곤마다 (내구도, 떨어지는 시각)을 담은 FORMAT_RGF 그림. 가로 STATE_WIDTH칸
    godot::PackedByteArray getState(int site) const;
    // 1이면 멀쩡하고 0이면 무너진다.
    float getHealth(int site) const;

protected:
    static void _bind_methods();

private:
    bool isSite(int site) const;

    std::vector<RuinModel> models;
    std::vector<RuinSite> sites;
    std::vector<int> active; // 폴리곤 상태가 있고 아직 멈추지 않은 건물
    std::vector<int> changed;
    std::vector<int> collapsed;
    RuinMesher mesher;
    RuinSolver solver;
    float clock = 0.0f;
};
