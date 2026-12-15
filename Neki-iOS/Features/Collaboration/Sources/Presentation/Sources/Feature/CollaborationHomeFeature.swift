//
//  CollaborationHomeFeature.swift
//  Neki-iOS
//
//  Created by J.H. Moon on 12/28/26.
//

import Foundation
import ComposableArchitecture
import os

/// 콜라보 탭의 첫 화면입니다. 위쪽 배너와, 브랜드 칩으로 거르는 진행 중·오픈 예정 콜라보 목록을 보여 줍니다.
@Reducer
struct CollaborationHomeFeature {
    private enum CancelID {
        case banners
        case brandChips
        case collaborations
    }

    @ObservableState
    struct State: Equatable {
        /// 홈 목록과 칩에 담는 진행 상태입니다. 종료된 콜라보는 전체보기에서만 봅니다.
        static let listStatuses: Set<CollaborationStatus> = [.ongoing, .upcoming]
        /// 목록 끝에서 이만큼 앞선 카드가 보이면 다음 페이지를 미리 받습니다.
        static let paginationPrefetchCount: Int = 6

        /// 배지를 정할 때 기준으로 삼는 한국 날짜입니다. 화면이 보일 때마다 새로 읽습니다.
        var today: KSTDay = Date().kstDay

        /// 위쪽 배너에 넣을 콜라보입니다. 비어 있으면 배너 영역을 숨깁니다.
        var banners: [Collaboration] = []
        var hasLoadedBanners: Bool = false

        /// 서버가 내려준 순서 그대로의 브랜드 칩입니다. `전체` 칩은 화면이 맨 앞에 따로 그립니다.
        var brandChips: [CollaborationFilterOptions.Brand] = []
        var hasLoadedBrandChips: Bool = false
        /// 고른 브랜드입니다. 비어 있으면 `전체`를 고른 상태입니다.
        var selectedBrandIDs: Set<PhotoBoothBrand.ID> = []

        /// 지금까지 받은 콜라보입니다.
        var collaborations: IdentifiedArrayOf<Collaboration> = []
        /// `collaborations`를 받을 때 쓴 조건입니다. 한 번도 받지 못했으면 없습니다.
        var loadedFilter: CollaborationListFilter?
        var nextPage: Int = CollaborationPaging.firstPage
        var hasNextPage: Bool = false
        /// 응답을 기다리는 목록 요청입니다. 응답은 이 값과 같을 때만 받아들입니다.
        var pendingListRequest: ListRequest?

        /// 지금 고른 칩으로 서버에 보내는 목록 조건입니다.
        var listFilter: CollaborationListFilter {
            CollaborationListFilter(brandIDs: selectedBrandIDs, statuses: Self.listStatuses)
        }

        /// 화면에 그릴 콜라보입니다.
        ///
        /// 칩을 막 바꿔 새 목록을 기다리는 동안에는, 받아 둔 목록에서 고른 브랜드의 콜라보만 먼저 보여 줍니다.
        var visibleCollaborations: IdentifiedArrayOf<Collaboration> {
            guard loadedFilter != listFilter, selectedBrandIDs.isEmpty == false else { return collaborations }
            return collaborations.filter { selectedBrandIDs.contains($0.brand.id) }
        }

        /// 지금 조건으로 받은 목록이 비어 있는지입니다. 받는 중이거나 받지 못했으면 `false`입니다.
        var isListEmpty: Bool {
            loadedFilter == listFilter && collaborations.isEmpty
        }

        /// 보여 줄 콜라보 없이 목록을 기다리는 중인지입니다.
        var isListLoading: Bool {
            pendingListRequest != nil && isListEmpty == false && visibleCollaborations.isEmpty
        }

        /// 이 카드가 보이면 다음 페이지를 받습니다.
        var paginationTriggerIDs: Set<Collaboration.ID> {
            Set(collaborations.suffix(Self.paginationPrefetchCount).map(\.id))
        }

        struct ListRequest: Equatable {
            let filter: CollaborationListFilter
            let page: Int
        }
    }

    enum Action {
        case onAppear
        case refresh
        case notificationButtonTapped
        case allBrandsChipTapped
        case brandChipTapped(PhotoBoothBrand.ID)
        case moreButtonTapped
        case bannerTapped(Collaboration)
        case cardTapped(Collaboration)
        case loadMore

        case bannersResponse(Result<[Collaboration], Error>)
        case brandChipsResponse(Result<[CollaborationFilterOptions.Brand], Error>)
        case collaborationsResponse(State.ListRequest, Result<CollaborationPage, Error>)

        case delegate(Delegate)
        enum Delegate {
            case requestNotificationList
            /// 전체보기를 열어 달라는 요청입니다. 홈에서 고른 브랜드를 그대로 넘깁니다.
            case requestAllCollaborations(selectedBrandIDs: Set<PhotoBoothBrand.ID>)
            case requestDetail(Collaboration)
        }
    }

    @Dependency(\.collaborationClient) private var collaborationClient
    @Dependency(\.date.now) private var now

    var body: some ReducerOf<Self> {
        Reduce { (state: inout State, action: Action) -> Effect<Action> in
            switch action {
            case .onAppear:
                state.today = now.kstDay
                var effects: [Effect<Action>] = []
                if state.hasLoadedBanners == false { effects.append(fetchBanners()) }
                if state.hasLoadedBrandChips == false { effects.append(fetchBrandChips()) }
                if state.loadedFilter != state.listFilter {
                    effects.append(fetchCollaborations(&state, page: CollaborationPaging.firstPage))
                } else if state.pendingListRequest != nil {
                    // 화면이 가려지며 당겨서 새로 고침이 끊기면 응답 없이 기다리는 표시만 남습니다. 다시 보일 때 풀어 다음 요청이 막히지 않게 합니다.
                    state.pendingListRequest = nil
                    effects.append(.cancel(id: CancelID.collaborations))
                }
                return .merge(effects)

            case .refresh:
                state.today = now.kstDay
                return .merge(
                    fetchBanners(),
                    fetchBrandChips(),
                    fetchCollaborations(&state, page: CollaborationPaging.firstPage)
                )

            case .notificationButtonTapped:
                return .send(.delegate(.requestNotificationList))

            case .allBrandsChipTapped:
                guard state.selectedBrandIDs.isEmpty == false else { return .none }
                state.selectedBrandIDs = []
                return fetchCollaborations(&state, page: CollaborationPaging.firstPage)

            case let .brandChipTapped(brandID):
                // 고른 브랜드가 하나도 없으면 `전체`를 고른 상태라, 마지막 브랜드를 풀면 저절로 `전체`로 돌아갑니다.
                state.selectedBrandIDs.formSymmetricDifference([brandID])
                return fetchCollaborations(&state, page: CollaborationPaging.firstPage)

            case .moreButtonTapped:
                return .send(.delegate(.requestAllCollaborations(selectedBrandIDs: state.selectedBrandIDs)))

            case let .bannerTapped(collaboration), let .cardTapped(collaboration):
                return .send(.delegate(.requestDetail(collaboration)))

            case .loadMore:
                guard state.pendingListRequest == nil else { return .none }
                // 첫 페이지를 받지 못한 채라면 처음부터 다시 받습니다.
                guard state.loadedFilter == state.listFilter else {
                    return fetchCollaborations(&state, page: CollaborationPaging.firstPage)
                }
                guard state.hasNextPage else { return .none }
                return fetchCollaborations(&state, page: state.nextPage)

            case let .bannersResponse(.success(banners)):
                state.banners = banners
                state.hasLoadedBanners = true
                return .none

            case let .bannersResponse(.failure(error)):
                Logger.presentation.error("Collaboration Banner Fetching Failed: \(error)")
                return .none

            case let .brandChipsResponse(.success(brandChips)):
                state.brandChips = brandChips
                state.hasLoadedBrandChips = true
                // 칩에서 사라진 브랜드를 고른 채로 두면 풀 방법이 없어, 남은 브랜드만 고른 상태로 맞춥니다.
                let remainingBrandIDs = state.selectedBrandIDs.intersection(brandChips.map(\.id))
                guard remainingBrandIDs != state.selectedBrandIDs else { return .none }
                state.selectedBrandIDs = remainingBrandIDs
                return fetchCollaborations(&state, page: CollaborationPaging.firstPage)

            case let .brandChipsResponse(.failure(error)):
                Logger.presentation.error("Collaboration Brand Chip Fetching Failed: \(error)")
                return .none

            case let .collaborationsResponse(request, result):
                // 칩을 바꾸기 전에 보낸 요청의 늦은 응답은 버립니다.
                guard state.pendingListRequest == request else { return .none }
                state.pendingListRequest = nil

                switch result {
                case let .success(page):
                    if request.page == CollaborationPaging.firstPage {
                        state.collaborations = IdentifiedArray(page.collaborations, uniquingIDsWith: { first, _ in first })
                    } else {
                        // 이미 있는 콜라보는 건너뜁니다.
                        state.collaborations.append(contentsOf: page.collaborations)
                    }
                    state.loadedFilter = request.filter
                    state.nextPage = request.page + 1
                    state.hasNextPage = page.hasNext

                case let .failure(error):
                    // 보이던 목록은 그대로 두고, 끝 근처 카드가 다시 보이면 같은 페이지를 다시 받습니다.
                    Logger.presentation.error("Collaboration List Fetching Failed: \(error)")
                }
                return .none

            case .delegate:
                return .none
            }
        }
    }
}

// MARK: - Effects

private extension CollaborationHomeFeature {
    func fetchBanners() -> Effect<Action> {
        .run { send in
            await send(.bannersResponse(Result { try await collaborationClient.fetchBanners() }))
        }
        .cancellable(id: CancelID.banners, cancelInFlight: true)
    }

    /// 홈 칩은 진행 중·오픈 예정 콜라보가 있는 브랜드입니다. 고른 브랜드와 상관없이 같은 칩을 받습니다.
    func fetchBrandChips() -> Effect<Action> {
        .run { send in
            await send(.brandChipsResponse(Result {
                try await collaborationClient.fetchFilterOptions(CollaborationListFilter(statuses: State.listStatuses)).brands
            }))
        }
        .cancellable(id: CancelID.brandChips, cancelInFlight: true)
    }

    /// 지금 고른 칩으로 목록 한 페이지를 받습니다. 먼저 보낸 목록 요청은 취소합니다.
    func fetchCollaborations(_ state: inout State, page: Int) -> Effect<Action> {
        let request = State.ListRequest(filter: state.listFilter, page: page)
        state.pendingListRequest = request
        return .run { send in
            await send(.collaborationsResponse(request, Result {
                try await collaborationClient.fetchCollaborations(request.filter, request.page, CollaborationPaging.size)
            }))
        }
        .cancellable(id: CancelID.collaborations, cancelInFlight: true)
    }
}
