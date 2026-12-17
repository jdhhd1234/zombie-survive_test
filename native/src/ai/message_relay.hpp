#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"

// 병사끼리 메시지를 주고받는다. 단계를 시작할 때 모두가 보낸 내용을 판(board)에 적고,
// 병사는 연결된 상대의 판만 읽는다. 그래서 정보는 한 단계에 한 홉씩 퍼진다.
// 공황에 빠진 병사는 보내지도 받지도 않는다.
class MessageRelay
{
public:
    void exchange(CrowdData& crowd, CombatScratch& scratch, float delta);

private:
    void gatherContacts(CrowdData& crowd, CombatScratch& scratch, std::size_t soldier, float delta);
    void offerFrom(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, int sender,
        int extraHops, float delta);
    void hearIntents(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier);
    void hearHelp(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier);
    void hearNews(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier);
    // 같은 분대 동료가 가진 더 새로운 지휘 명령을 받아 둔다. 그러면 다음 단계에 내 이웃도 듣는다.
    void hearOrders(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier);
    void answerCover(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier);

    // 연결 상대와 무전 상대를 senders에 모은다. 의도와 엄호는 믿을 수 있는 상대에게만 듣는다.
    void collectSenders(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
        bool trustedOnly);
    void addOffer(std::uint32_t uid, float x, float z, float age, std::uint8_t hops, float selfX, float selfZ);

    std::vector<int> senders;
    std::vector<ContactOffer> offers;
};
