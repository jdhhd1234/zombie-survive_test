#pragma once

#include <godot_cpp/variant/quaternion.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <array>
#include <cstdint>
#include <vector>

// 건물을 이루는 부재와 붕괴 수치. 거리는 미터, 시간은 초. 모든 좌표는 모델 좌표다.

// 뼈대 나누기
constexpr float RUIN_STOREY = 3.3f;       // 한 층의 높이 기준
constexpr float RUIN_BAY = 4.4f;          // 기둥 사이 간격 기준
constexpr int RUIN_MAX_BAYS = 8;
constexpr float RUIN_TALL = 40.0f;        // 이보다 높은 건물은 칸을 크게 나눈다
constexpr int RUIN_TALL_BAYS = 4;
constexpr float RUIN_COLUMN_SIZE = 0.45f;
constexpr float RUIN_BEAM_WIDTH = 0.32f;
constexpr float RUIN_BEAM_DEPTH = 0.42f;
constexpr float RUIN_SLAB_THICKNESS = 0.26f;
constexpr float RUIN_WALL_THICKNESS = 0.28f;
constexpr float RUIN_INSET = 0.34f;       // 외벽 면에서 기둥 중심까지

// 손상. 부재 하나를 한 번에 부수는 피해는 건물 강도에 아래 배율을 곱한 값이다.
constexpr float RUIN_REACH = 0.6f;        // 폭발 반지름 가운데 구조를 부수는 비율
constexpr float RUIN_FALLOFF = 0.8f;

// 하중과 피로
constexpr float RUIN_SAFETY = 2.4f;       // 기둥은 원래 하중의 이만큼까지 버틴다
constexpr float RUIN_STRESS_LIMIT = 0.8f; // 버틸 수 있는 하중의 이 비율부터 피로가 쌓인다
constexpr float RUIN_FATIGUE = 0.25f;
constexpr float RUIN_BRIDGE_FATIGUE = 0.012f; // 끊긴 기둥의 하중을 넘겨주는 보가 약해지는 빠르기
constexpr float RUIN_WALL_HELP = 0.25f;   // 곁의 벽체 하나가 기둥을 돕는 비율
constexpr float RUIN_IMPACT = 0.0022f;    // 떨어진 덩어리가 아래 슬래브를 때리는 세기
constexpr float RUIN_SOLVE_STEP = 0.1f;
constexpr float RUIN_COLLAPSED = 0.5f;    // 서 있는 부재의 무게가 이보다 적으면 무너진 건물로 친다
constexpr float RUIN_EMPTY = 0.02f;       // 이보다 적게 남으면 더 부술 것이 없다

// 잔해
constexpr float RUIN_GRAVITY = 9.8f;
constexpr float RUIN_PILE_CELL = 2.0f;
constexpr float RUIN_PILE_MARGIN = 8.0f;  // 건물 밖으로 잔해가 쌓일 수 있는 폭
constexpr float RUIN_PILE_BULK = 1.35f;   // 잔해 더미는 빈틈 때문에 부피가 는다
constexpr float RUIN_SETTLE = 0.3f;
constexpr float RUIN_BLOCK_HEIGHT = 1.1f; // 이보다 높이 쌓인 잔해는 길을 막는다

constexpr int RUIN_STATE_WIDTH = 256;     // 상태 텍스처의 가로 칸 수
constexpr int RUIN_STATE_TEXELS = 2;      // 덩어리마다 (자리, 내구도), (회전)

// 부재 종류
constexpr std::uint8_t RUIN_COLUMN = 0;
constexpr std::uint8_t RUIN_BEAM = 1;
constexpr std::uint8_t RUIN_SLAB = 2;
constexpr std::uint8_t RUIN_WALL = 3;
constexpr std::uint8_t RUIN_ROOF = 4;
constexpr std::array<float, 5> RUIN_TOUGHNESS = { 2.3f, 1.8f, 1.6f, 1.0f, 0.9f };

// 부재 상태
constexpr std::uint8_t RUIN_STANDING = 0;
constexpr std::uint8_t RUIN_HANGING = 1; // 한쪽 받침만 남아 기울어 걸린 슬래브
constexpr std::uint8_t RUIN_FALLEN = 2;

// 벽의 방향: +X, -X, +Z, -Z
constexpr int RUIN_SIDES = 4;
constexpr std::array<int, RUIN_SIDES> RUIN_SIDE_X = { 1, -1, 0, 0 };
constexpr std::array<int, RUIN_SIDES> RUIN_SIDE_Z = { 0, 0, 1, -1 };

// 기둥, 보, 슬래브, 벽체, 지붕 가운데 하나
struct RuinElement
{
    std::uint8_t type = RUIN_COLUMN;
    int bayX = 0;
    int bayZ = 0;
    int storey = 0;
    int side = 0; // 벽체의 방향
    godot::Vector3 center;
    godot::Vector3 half;
    // 받쳐 주는 절점. 기둥은 자기 머리 절점 하나를 담는다.
    // 벽은 앞의 둘이 아래층 받침(1층은 땅이 받쳐서 비어 있다), 뒤의 둘이 양끝 기둥이다.
    std::array<int, 4> nodes = { -1, -1, -1, -1 };
    float weight = 0.0f;
    float design = 1.0f;  // 멀쩡할 때 기둥이 지는 하중
    int firstPiece = 0;
    int pieceCount = 0;
    bool present = true;  // 원본 건물에 벽이 없는 자리는 false
};

// 함께 움직이는 덩어리. 부재 하나가 떨어져 부딪히면 이 단위로 쪼개진다.
struct RuinPiece
{
    int element = 0;
    godot::Vector3 center;
    godot::Vector3 half;
};

// 층과 칸으로 나눈 뼈대. 절점은 층마다 (baysX + 1) * (baysZ + 1)개이고 그 층 기둥의 머리다.
struct RuinFrame
{
    int baysX = 1;
    int baysZ = 1;
    int storeys = 1;
    float minX = 0.0f; // 외벽 면
    float maxX = 0.0f;
    float minZ = 0.0f;
    float maxZ = 0.0f;
    float storeyHeight = RUIN_STOREY;
    std::vector<int> bayStoreys;
    std::vector<int> nearestBay; // 빈 칸의 외벽 조각을 맡을 가장 가까운 칸
    std::vector<int> columnOf;   // 절점 -> 부재. 없으면 -1
    std::vector<int> beamX;      // 절점에서 +X 이웃 절점으로 가는 보
    std::vector<int> beamZ;
    std::vector<int> slabOf;     // (층, 칸) -> 부재
    std::vector<int> wallOf;     // (층, 칸, 방향) -> 부재
    std::vector<int> roofOf;     // 칸 -> 부재
    std::vector<RuinElement> elements;
    std::vector<RuinPiece> pieces;
};

// 그릴 삼각형 묶음. 꼭짓점마다 위치 3, 법선 3, UV 2, 덩어리 번호 1
constexpr std::size_t RUIN_CORNER = 9;
struct RuinSurface
{
    std::vector<float> corners;
};

struct RuinModel
{
    RuinFrame frame;
    std::vector<RuinSurface> surfaces; // 원본 표면들과 마지막에 콘크리트 속살 하나
};

// 덩어리 하나의 움직임
constexpr std::uint8_t CHUNK_FIXED = 0;
constexpr std::uint8_t CHUNK_FALLING = 1;
constexpr std::uint8_t CHUNK_SETTLING = 2;
constexpr std::uint8_t CHUNK_RESTING = 3;
struct RuinChunk
{
    std::uint8_t state = CHUNK_FIXED;
    int restOn = -1; // 얹혀 있는 슬래브 부재. 땅이면 -1
    float timer = 0.0f;
    float span = RUIN_SETTLE;
    godot::Vector3 position;
    godot::Vector3 velocity;
    godot::Vector3 spin;
    godot::Quaternion turn;
    godot::Vector3 fromPosition;
    godot::Quaternion fromTurn;
    godot::Vector3 goalPosition;
    godot::Quaternion goalTurn;
};

// 받침을 잃은 부재. RuinSolver가 내고 RuinDebris가 떨어뜨린다.
constexpr std::uint8_t RELEASE_FALL = 0;
constexpr std::uint8_t RELEASE_SHATTER = 1; // 폭발에 직접 부서져 덩어리로 흩어진다
constexpr std::uint8_t RELEASE_HANG = 2;    // pivot 쪽 두 절점에 매달려 기운다
struct RuinRelease
{
    int element = 0;
    std::uint8_t kind = RELEASE_FALL;
    godot::Vector3 origin; // 폭발 지점 또는 매달린 변의 가운데
};

// 덩어리가 떨어져 부딪힌 자리
struct RuinImpact
{
    godot::Vector3 at;
    float weight = 0.0f;
    float speed = 0.0f;
    int slab = -1;
};

// 상처 입은 건물 하나의 상태
struct RuinBody
{
    int model = -1; // 아직 맞은 적이 없으면 -1
    std::vector<float> integrity;    // 부재마다 1(멀쩡)에서 0(부서짐)
    std::vector<std::uint8_t> state; // 부재마다 RUIN_STANDING 등
    std::vector<float> rubble;       // 슬래브 위에 쌓인 잔해의 무게
    std::vector<std::uint8_t> held;  // 절점마다 0: 받침 없음, 1: 기둥, 2: 이웃 기둥이 보로 받침
    std::vector<RuinChunk> chunks;
    std::vector<float> pile;         // 땅에 쌓인 잔해 높이
    int pileWidth = 0;
    int pileDepth = 0;
    bool stressed = true;  // 피로가 쌓이는 중이라 계속 계산해야 한다
    bool moving = false;
    bool collapsed = false;
    bool groundChanged = false; // 1층의 벽, 기둥, 잔해가 바뀌어 길을 다시 그려야 한다
    float pause = 0.0f;    // 마지막 하중 계산 뒤로 지난 시간
};

// 부술 수 있는 물체의 자리. 회전은 Godot의 Y축 회전과 같다.
struct RuinSite
{
    float x = 0.0f;
    float z = 0.0f;
    float halfX = 0.0f;
    float halfZ = 0.0f;
    float cosA = 1.0f;
    float sinA = 0.0f;
    float yaw = 0.0f;
    float scale = 1.0f;
    float originX = 0.0f; // 모델 원점
    float originZ = 0.0f;
    float toughness = 1.0f; // 벽체 하나를 한 번에 부수는 피해
    bool gone = false;
    RuinBody body;
};
