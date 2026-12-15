//
//  CollaborationHomeFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 12/28/26.
//

import ComposableArchitecture
import Foundation
import Testing
@testable import Neki_iOS

@MainActor
struct CollaborationHomeFeatureTests {
    // MARK: - 처음 불러오기

    @Test("화면이 보이면 배너와, 진행 중·오픈 예정 조건으로 브랜드 칩·목록 첫 페이지를 받는다")
    func onAppear_fetchesBannersBrandChipsAndFirstPage() async throws {
        let calls = LockIsolated<[ListCall]>([])
        let chipFilters = LockIsolated<[CollaborationListFilter]>([])
        let now = try Self.makeDate("2026-12-28T23:30:00")
        let store = makeStore(calls: calls) {
            $0.date.now = now
            $0.collaborationClient.fetchBanners = { [Self.makeCollaboration(id: 90)] }
            $0.collaborationClient.fetchFilterOptions = { filter in
                chipFilters.withValue { $0.append(filter) }
                return CollaborationFilterOptions(brands: [Self.makeChip(id: 1), Self.makeChip(id: 2)], statuses: [])
            }
            $0.collaborationClient.fetchCollaborations = { filter, page, size in
                calls.withValue { $0.append(ListCall(filter: filter, page: page, size: size)) }
                return CollaborationPage(collaborations: [Self.makeCollaboration(id: 1), Self.makeCollaboration(id: 2)], hasNext: true)
            }
        }

        await store.send(.onAppear)
        await settle(store)

        let homeFilter = CollaborationListFilter(statuses: [.ongoing, .upcoming])
        #expect(chipFilters.value == [homeFilter])
        #expect(calls.value == [ListCall(filter: homeFilter, page: 0, size: 20)])
        #expect(store.state.today == KSTDay(year: 2026, month: 12, day: 28))
        #expect(store.state.banners.map(\.id) == [90])
        #expect(store.state.brandChips.map(\.id) == [1, 2])
        #expect(store.state.selectedBrandIDs.isEmpty)
        #expect(store.state.collaborations.map(\.id) == [1, 2])
        #expect(store.state.hasNextPage)
        #expect(store.state.isListEmpty == false)
    }

    @Test("이미 받은 화면이 다시 보이면 다시 받지 않고 오늘 날짜만 새로 읽는다")
    func onAppear_whenLoaded_doesNotFetchAgain() async throws {
        let calls = LockIsolated<[ListCall]>([])
        let bannerCallCount = LockIsolated(0)
        let now = try LockIsolated(Self.makeDate("2026-12-28T23:30:00"))
        let store = makeStore(calls: calls) {
            $0.date = DateGenerator { now.value }
            $0.collaborationClient.fetchBanners = {
                bannerCallCount.withValue { $0 += 1 }
                return []
            }
        }

        await store.send(.onAppear)
        await settle(store)
        try now.setValue(Self.makeDate("2026-12-29T00:10:00"))
        await store.send(.onAppear)
        await settle(store)

        #expect(calls.value.count == 1)
        #expect(bannerCallCount.value == 1)
        #expect(store.state.today == KSTDay(year: 2026, month: 12, day: 29))
    }

    @Test("목록을 받았는데 하나도 없을 때만 빈 목록으로 본다")
    func isListEmpty_onlyAfterLoadingEmptyPage() async {
        let gate = AsyncStream.makeStream(of: Void.self)
        let store = makeStore {
            $0.collaborationClient.fetchCollaborations = { _, _, _ in
                for await _ in gate.stream { break }
                return CollaborationPage(collaborations: [], hasNext: false)
            }
        }

        #expect(store.state.isListEmpty == false)

        await store.send(.onAppear)
        #expect(store.state.isListEmpty == false)
        #expect(store.state.isListLoading)

        gate.continuation.yield()
        await settle(store)
        #expect(store.state.isListEmpty)
        #expect(store.state.isListLoading == false)
    }

    @Test("배너를 받지 못하면 다음에 화면이 보일 때 다시 받는다")
    func onAppear_afterBannerFailure_fetchesBannersAgain() async {
        let bannerCallCount = LockIsolated(0)
        let store = makeStore {
            $0.collaborationClient.fetchBanners = {
                bannerCallCount.withValue { $0 += 1 }
                throw FetchFailure()
            }
        }

        await store.send(.onAppear)
        await settle(store)
        await store.send(.onAppear)
        await settle(store)

        #expect(bannerCallCount.value == 2)
        #expect(store.state.hasLoadedBanners == false)
    }

    // MARK: - 브랜드 칩

    @Test("브랜드 칩을 누르면 전체가 풀리고, 여러 브랜드를 함께 고를 수 있다")
    func brandChipTapped_selectsMultipleBrands() async {
        let store = makeStore()

        await store.send(.brandChipTapped(1))
        #expect(store.state.selectedBrandIDs == [1])

        await store.send(.brandChipTapped(2))
        #expect(store.state.selectedBrandIDs == [1, 2])
    }

    @Test("전체 칩을 누르면 고른 브랜드가 모두 풀린다")
    func allBrandsChipTapped_clearsSelectedBrands() async {
        var state = CollaborationHomeFeature.State()
        state.selectedBrandIDs = [1, 2]
        let store = makeStore(initialState: state)

        await store.send(.allBrandsChipTapped)

        #expect(store.state.selectedBrandIDs.isEmpty)
    }

    @Test("고른 브랜드를 모두 풀면 전체로 돌아간다")
    func brandChipTapped_deselectingLastBrand_returnsToAll() async {
        var state = CollaborationHomeFeature.State()
        state.selectedBrandIDs = [1]
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: state, calls: calls)

        await store.send(.brandChipTapped(1))
        await settle(store)

        #expect(store.state.selectedBrandIDs.isEmpty)
        #expect(calls.value.map(\.filter.brandIDs) == [[]])
    }

    @Test("전체를 고른 채로 전체 칩을 누르면 다시 받지 않는다")
    func allBrandsChipTapped_whenAllSelected_doesNotFetch() async {
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(calls: calls)

        await store.send(.allBrandsChipTapped)
        await settle(store)

        #expect(calls.value.isEmpty)
    }

    @Test("칩을 바꾸면 고른 브랜드로 첫 페이지부터 다시 받아 목록을 바꾼다")
    func brandChipTapped_refetchesFromFirstPage() async {
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: makeLoadedState(ids: Array(1...40), nextPage: 2), calls: calls) {
            $0.collaborationClient.fetchCollaborations = { filter, page, size in
                calls.withValue { $0.append(ListCall(filter: filter, page: page, size: size)) }
                return CollaborationPage(collaborations: [Self.makeCollaboration(id: 7, brandID: 3)], hasNext: false)
            }
        }

        await store.send(.brandChipTapped(3))
        await settle(store)

        let filter = CollaborationListFilter(brandIDs: [3], statuses: [.ongoing, .upcoming])
        #expect(calls.value == [ListCall(filter: filter, page: 0, size: 20)])
        #expect(store.state.collaborations.map(\.id) == [7])
        #expect(store.state.loadedFilter == filter)
        #expect(store.state.nextPage == 1)
        #expect(store.state.hasNextPage == false)
    }

    @Test("칩을 바꾸고 새 목록을 기다리는 동안에는 받아 둔 목록에서 고른 브랜드만 보여 준다")
    func visibleCollaborations_whileWaiting_showsLoadedOnesOfSelectedBrands() async {
        var state = makeLoadedState(ids: [1, 2, 3])
        state.collaborations = [
            Self.makeCollaboration(id: 1, brandID: 1),
            Self.makeCollaboration(id: 2, brandID: 2),
            Self.makeCollaboration(id: 3, brandID: 1)
        ]
        let gate = AsyncStream.makeStream(of: Void.self)
        let store = makeStore(initialState: state) {
            $0.collaborationClient.fetchCollaborations = { _, _, _ in
                for await _ in gate.stream { break }
                return CollaborationPage(collaborations: [], hasNext: false)
            }
        }

        await store.send(.brandChipTapped(1))

        #expect(store.state.visibleCollaborations.map(\.id) == [1, 3])
        #expect(store.state.isListEmpty == false)

        gate.continuation.yield()
        await settle(store)

        #expect(store.state.visibleCollaborations.isEmpty)
        #expect(store.state.isListEmpty)
    }

    @Test("칩을 바꾸기 전에 보낸 요청의 늦은 응답은 버린다")
    func collaborationsResponse_fromStaleRequest_isIgnored() async {
        let gate = AsyncStream.makeStream(of: Void.self)
        let store = makeStore(initialState: makeLoadedState(ids: [1, 2])) {
            $0.collaborationClient.fetchCollaborations = { _, _, _ in
                for await _ in gate.stream { break }
                return CollaborationPage(collaborations: [Self.makeCollaboration(id: 7, brandID: 3)], hasNext: false)
            }
        }
        let staleRequest = CollaborationHomeFeature.State.ListRequest(
            filter: CollaborationListFilter(statuses: [.ongoing, .upcoming]),
            page: 1
        )

        await store.send(.brandChipTapped(3))
        await store.send(.collaborationsResponse(staleRequest, .success(
            CollaborationPage(collaborations: [Self.makeCollaboration(id: 99)], hasNext: true)
        )))

        #expect(store.state.collaborations.map(\.id) == [1, 2])
        #expect(store.state.pendingListRequest?.filter.brandIDs == [3])

        gate.continuation.yield()
        await settle(store)

        #expect(store.state.collaborations.map(\.id) == [7])
    }

    @Test("칩 목록에서 사라진 브랜드는 고른 브랜드에서 빼고 목록을 다시 받는다")
    func brandChipsResponse_dropsMissingSelectedBrands() async {
        var state = makeLoadedState(ids: [1, 2])
        state.selectedBrandIDs = [1, 5]
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: state, calls: calls)

        await store.send(.brandChipsResponse(.success([Self.makeChip(id: 1), Self.makeChip(id: 2)])))
        await settle(store)

        #expect(store.state.selectedBrandIDs == [1])
        #expect(calls.value.map(\.filter.brandIDs) == [[1]])
    }

    // MARK: - 이어 받기

    @Test("끝 근처 카드가 보이면 같은 조건으로 다음 페이지를 받아 뒤에 붙인다")
    func loadMore_appendsNextPage() async {
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: makeLoadedState(ids: Array(1...20)), calls: calls) {
            $0.collaborationClient.fetchCollaborations = { filter, page, size in
                calls.withValue { $0.append(ListCall(filter: filter, page: page, size: size)) }
                // 서버 목록이 그사이 밀려 앞 페이지의 20번이 다시 내려온 상황입니다.
                return CollaborationPage(collaborations: (20...39).map { Self.makeCollaboration(id: $0) }, hasNext: false)
            }
        }

        #expect(store.state.paginationTriggerIDs == Set(15...20))

        await store.send(.loadMore)
        await settle(store)

        #expect(calls.value == [ListCall(filter: CollaborationListFilter(statuses: [.ongoing, .upcoming]), page: 1, size: 20)])
        #expect(store.state.collaborations.map(\.id) == Array(1...39))
        #expect(store.state.nextPage == 2)
        #expect(store.state.hasNextPage == false)
    }

    @Test("마지막 페이지까지 받았으면 더 받지 않는다")
    func loadMore_onLastPage_doesNotFetch() async {
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: makeLoadedState(ids: [1, 2], hasNextPage: false), calls: calls)

        await store.send(.loadMore)
        await settle(store)

        #expect(calls.value.isEmpty)
    }

    @Test("목록을 받는 중에는 다음 페이지를 겹쳐 받지 않는다")
    func loadMore_whilePending_doesNotFetch() async {
        var state = makeLoadedState(ids: Array(1...20))
        state.pendingListRequest = .init(filter: state.listFilter, page: 1)
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: state, calls: calls)

        await store.send(.loadMore)
        await settle(store)

        #expect(calls.value.isEmpty)
    }

    @Test("다음 페이지를 받지 못하면 보이던 목록을 그대로 두고, 끝에서 같은 페이지를 다시 받는다")
    func loadMore_afterFailure_keepsListAndRetriesSamePage() async {
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: makeLoadedState(ids: Array(1...20)), calls: calls) {
            $0.collaborationClient.fetchCollaborations = { filter, page, size in
                let isFirstTry = calls.withValue { calls in
                    calls.append(ListCall(filter: filter, page: page, size: size))
                    return calls.count == 1
                }
                if isFirstTry { throw FetchFailure() }
                return CollaborationPage(collaborations: (21...25).map { Self.makeCollaboration(id: $0) }, hasNext: false)
            }
        }

        await store.send(.loadMore)
        await settle(store)

        #expect(store.state.collaborations.map(\.id) == Array(1...20))
        #expect(store.state.hasNextPage)
        #expect(store.state.pendingListRequest == nil)

        await store.send(.loadMore)
        await settle(store)

        #expect(calls.value.map(\.page) == [1, 1])
        #expect(store.state.collaborations.map(\.id) == Array(1...25))
        #expect(store.state.hasNextPage == false)
    }

    @Test("첫 페이지를 받지 못했으면 빈 목록으로 보지 않고, 다음에 처음부터 다시 받는다")
    func loadMore_afterFirstPageFailure_fetchesFirstPage() async {
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(calls: calls) {
            $0.collaborationClient.fetchCollaborations = { filter, page, size in
                calls.withValue { $0.append(ListCall(filter: filter, page: page, size: size)) }
                throw FetchFailure()
            }
        }

        await store.send(.onAppear)
        await settle(store)

        #expect(store.state.isListEmpty == false)
        #expect(store.state.isListLoading == false)

        await store.send(.loadMore)
        await settle(store)

        #expect(calls.value.map(\.page) == [0, 0])
    }

    @Test("당겨서 새로 고치면 배너·브랜드 칩·목록 첫 페이지를 모두 다시 받는다")
    func refresh_fetchesEverythingAgain() async {
        var state = makeLoadedState(ids: Array(1...40), nextPage: 2)
        state.hasLoadedBanners = true
        state.hasLoadedBrandChips = true
        state.selectedBrandIDs = [1]
        state.loadedFilter = state.listFilter
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: state, calls: calls) {
            $0.collaborationClient.fetchBanners = { [Self.makeCollaboration(id: 90)] }
            $0.collaborationClient.fetchFilterOptions = { _ in
                CollaborationFilterOptions(brands: [Self.makeChip(id: 1)], statuses: [])
            }
        }

        await store.send(.refresh)
        await settle(store)

        #expect(calls.value == [ListCall(filter: CollaborationListFilter(brandIDs: [1], statuses: [.ongoing, .upcoming]), page: 0, size: 20)])
        #expect(store.state.banners.map(\.id) == [90])
        #expect(store.state.brandChips.map(\.id) == [1])
        #expect(store.state.collaborations.isEmpty)
        #expect(store.state.isListEmpty)
    }

    @Test("응답 없이 기다리는 표시만 남았으면 화면이 다시 보일 때 풀어 이어 받을 수 있게 한다")
    func onAppear_withStuckPendingRequest_clearsIt() async {
        var state = makeLoadedState(ids: Array(1...20))
        state.hasLoadedBanners = true
        state.hasLoadedBrandChips = true
        state.pendingListRequest = .init(filter: state.listFilter, page: 0)
        let calls = LockIsolated<[ListCall]>([])
        let store = makeStore(initialState: state, calls: calls)

        await store.send(.onAppear)
        await settle(store)

        #expect(store.state.pendingListRequest == nil)

        await store.send(.loadMore)
        await settle(store)

        #expect(calls.value.map(\.page) == [1])
    }

    // MARK: - 다른 화면으로

    @Test("더보기를 누르면 고른 브랜드를 그대로 넘겨 전체보기를 요청한다")
    func moreButtonTapped_requestsAllCollaborationsWithSelectedBrands() async {
        var state = CollaborationHomeFeature.State()
        state.selectedBrandIDs = [2, 5]
        let store = makeStore(initialState: state)

        await store.send(.moreButtonTapped)

        await store.receive { action in
            guard case let .delegate(.requestAllCollaborations(selectedBrandIDs)) = action else { return false }
            return selectedBrandIDs == [2, 5]
        }
    }

    @Test("카드나 배너를 누르면 그 콜라보의 상세를 요청한다")
    func cardOrBannerTapped_requestsDetail() async {
        let store = makeStore()

        await store.send(.cardTapped(Self.makeCollaboration(id: 3)))
        await store.receive { action in
            guard case let .delegate(.requestDetail(collaboration)) = action else { return false }
            return collaboration.id == 3
        }

        await store.send(.bannerTapped(Self.makeCollaboration(id: 90)))
        await store.receive { action in
            guard case let .delegate(.requestDetail(collaboration)) = action else { return false }
            return collaboration.id == 90
        }
    }
}

// MARK: - Helpers

private struct ListCall: Equatable {
    let filter: CollaborationListFilter
    let page: Int
    let size: Int
}

private struct FetchFailure: Error {}

private extension CollaborationHomeFeatureTests {
    func makeStore(
        initialState: CollaborationHomeFeature.State = .init(),
        calls: LockIsolated<[ListCall]> = .init([]),
        dependencies updateDependencies: @escaping (inout DependencyValues) -> Void = { _ in }
    ) -> TestStoreOf<CollaborationHomeFeature> {
        let store = TestStore(initialState: initialState) {
            CollaborationHomeFeature()
        } withDependencies: {
            $0.date.now = Date(timeIntervalSince1970: 0)
            $0.collaborationClient.fetchBanners = { [] }
            $0.collaborationClient.fetchFilterOptions = { _ in CollaborationFilterOptions(brands: [], statuses: []) }
            $0.collaborationClient.fetchCollaborations = { filter, page, size in
                calls.withValue { $0.append(ListCall(filter: filter, page: page, size: size)) }
                return CollaborationPage(collaborations: [], hasNext: false)
            }
            updateDependencies(&$0)
        }
        store.exhaustivity = .off
        return store
    }

    /// 보낸 요청이 모두 끝나기를 기다린 뒤, 그 응답까지 상태에 반영합니다.
    func settle(_ store: TestStoreOf<CollaborationHomeFeature>) async {
        await store.finish()
        await store.skipReceivedActions(strict: false)
    }

    /// 전체 칩으로 목록을 받아 둔 상태입니다.
    func makeLoadedState(ids: [Int], nextPage: Int = 1, hasNextPage: Bool = true) -> CollaborationHomeFeature.State {
        var state = CollaborationHomeFeature.State()
        state.collaborations = IdentifiedArray(uniqueElements: ids.map { Self.makeCollaboration(id: $0) })
        state.loadedFilter = state.listFilter
        state.nextPage = nextPage
        state.hasNextPage = hasNextPage
        return state
    }

    nonisolated static func makeCollaboration(id: Int, brandID: Int = 1) -> Collaboration {
        Collaboration(
            id: id,
            name: "콜라보 \(id)",
            imageURL: nil,
            brand: CollaborationBrand(id: brandID, name: "브랜드 \(brandID)", imageURL: nil),
            status: .ongoing,
            startDate: nil,
            endDate: nil,
            isNew: false
        )
    }

    nonisolated static func makeChip(id: Int) -> CollaborationFilterOptions.Brand {
        CollaborationFilterOptions.Brand(id: id, name: "브랜드 \(id)", count: 1)
    }

    /// 시간대 표시가 없는 한국 시각 문자열을 `Date`로 바꿉니다.
    nonisolated static func makeDate(_ koreanTime: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: koreanTime + "+09:00"))
    }
}
