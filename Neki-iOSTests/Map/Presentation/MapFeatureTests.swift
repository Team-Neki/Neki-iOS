//
//  MapFeatureTests.swift
//  Neki-iOSTests
//
//  Created by J.H. Moon on 9/29/26.
//

import ComposableArchitecture
import CoreLocation
import Foundation
import Testing
@testable import Neki_iOS

@MainActor
struct MapFeatureTests {
    @Test("지역·역 검색 결과로 바꾸면 기존 탭과 필터를 섞지 않도록 처음 값으로 되돌린다")
    func didSelectSearchResult_resetsTabAndFilters() {
        let store = makeStore()

        selectSearchResult(regionCandidate, result: regionResult, in: store)

        #expect(store.photoBoothListState.selectedTab == .nearby)
        #expect(store.photoBoothListState.filteredBrands.isEmpty)
        #expect(store.isFavoriteMarkerFilterEnabled == false)
    }

    @Test("검색 결과에서 고른 필터가 있어도 검색을 끝내면 시트 높이와 탭·필터를 지도 탭 첫 진입 값으로 되돌린다")
    func didTapClearSearchButton_afterSearchResult_resetsToInitialValues() {
        let store = makeStore()
        selectSearchResult(regionCandidate, result: regionResult, in: store)
        store.send(.photoBoothListAction(.selectFilterOption(life4cut)))
        store.send(.didTapFavoriteMarkerFilterButton)

        store.send(.didTapClearSearchButton)

        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.photoBoothListState.isSearchResultPresented == false)
        #expect(store.photoBoothListState.selectedTab == .nearby)
        #expect(store.photoBoothListState.filteredBrands.isEmpty)
        #expect(store.isFavoriteMarkerFilterEnabled == false)
    }

    @Test("부스를 직접 고른 검색은 탭과 필터를 그대로 두고, 검색을 끝내면 지도 탭 첫 진입 값으로 되돌린다")
    func didTapClearSearchButton_afterPhotoBoothCandidate_resetsToInitialValues() {
        let store = makeStore()
        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)
        #expect(store.photoBoothListState.selectedTab == .favorite)
        #expect(store.photoBoothListState.filteredBrands == [photoism])
        #expect(store.isFavoriteMarkerFilterEnabled)

        store.send(.didTapClearSearchButton)

        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.photoBoothListState.selectedTab == .nearby)
        #expect(store.photoBoothListState.filteredBrands.isEmpty)
        #expect(store.isFavoriteMarkerFilterEnabled == false)
    }

    @Test("부스 후보를 고르면 조회한 그 지점을 선택하고 결과 시트는 띄우지 않는다")
    func didSelectSearchResult_withSinglePhotoBooth_selectsPhotoBooth() {
        let store = makeStore()

        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)

        #expect(store.selectedBooth == searchedPhotoBooth)
        #expect(store.photoBoothListState.isSearchResultPresented == false)
    }

    @Test(
        "부스 후보의 조회 결과가 없거나 한 지점으로 좁혀지지 않으면 지역·역처럼 결과 시트로 보여 준다",
        arguments: [0, 2]
    )
    func didSelectSearchResult_withoutSinglePhotoBooth_presentsSearchResult(photoBoothCount: Int) {
        let store = makeStore()
        // 지도에서 숨긴 지점이면 0건이, 같은 이름의 지점이 있으면 여러 건이 올 수 있습니다.
        let photoBooths = (0..<photoBoothCount).map { makePhotoBooth(id: String($0 + 1)) }

        selectSearchResult(
            photoBoothCandidate,
            result: PhotoBoothSearchResult(photoBooths: photoBooths, brandFilters: []),
            in: store
        )

        #expect(store.selectedBooth == nil)
        #expect(store.photoBoothListState.isSearchResultPresented)
        // 0건이면 결과가 없다는 안내가 다 보이도록 결과 없음 높이로 올립니다.
        let expectedStage: MapFeature.SheetStage = photoBoothCount == .zero ? .emptySearchResult : .second
        #expect(store.detent == expectedStage.detent)
        #expect(Array(store.photoBooths) == photoBooths)
    }

    @Test("재탐색 버튼이 떠 있을 때 부스든 지역이든 검색 결과를 고르면 버튼을 내린다", arguments: [true, false])
    func didSelectSearchResult_hidesExploreHereButton(selectsPhotoBooth: Bool) {
        let store = makeStore()
        store.send(.cameraMotionStarted)
        #expect(store.isExploreHereButtonVisible)

        if selectsPhotoBooth {
            selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)
        } else {
            selectSearchResult(regionCandidate, result: regionResult, in: store)
        }

        #expect(store.isExploreHereButtonVisible == false)
    }

    @Test("검색 결과를 보는 동안에는 카메라가 움직여도 재탐색 버튼을 띄우지 않고, 검색을 끝내면 다시 띄운다")
    func cameraMotionStarted_showsExploreHereButtonOnlyWithoutSearchResult() {
        let store = makeStore()
        selectSearchResult(regionCandidate, result: regionResult, in: store)

        store.send(.cameraMotionStarted)
        #expect(store.isExploreHereButtonVisible == false)

        store.send(.didTapClearSearchButton)
        store.send(.cameraMotionStarted)
        #expect(store.isExploreHereButtonVisible)
    }

    @Test("부스 하나를 바로 고른 검색에서 상세를 닫으면 검색을 끝내지 않고 고른 부스의 이름으로 검색 화면을 다시 연다")
    func didTapCloseDetail_afterSinglePhotoBoothSearch_presentsSearch() {
        let store = makeStore()
        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)

        store.send(.didTapCloseDetail)

        #expect(store.isSearchPresented)
        #expect(store.selectedBooth == nil)
        #expect(store.photoBoothSearchState.searchText == photoBoothCandidate.keyword)
        #expect(store.photoBoothSearchState.query?.rawValue == photoBoothCandidate.keyword)
        #expect(store.appliedSearchQuery?.rawValue == photoBoothCandidate.keyword)
    }

    @Test("상세를 닫고 돌아온 검색 화면에서 후보를 고르지 않고 나가면 검색을 끝내고 지도 탭 첫 진입 값으로 되돌린다")
    func dismissSearch_afterClosingSinglePhotoBoothDetail_endsSearch() {
        let store = makeStore()
        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)
        store.send(.didTapCloseDetail)

        store.send(.photoBoothSearchAction(.dismissSearch))

        #expect(store.isSearchPresented == false)
        #expect(store.appliedSearchQuery == nil)
        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.photoBoothListState.selectedTab == .nearby)
        #expect(store.photoBoothListState.filteredBrands.isEmpty)
        #expect(store.isFavoriteMarkerFilterEnabled == false)
    }

    @Test("부스 상세를 띄운 채 검색어를 눌러 검색 화면에 들어갔다가 나오면 부스 상세로 돌아온다")
    func dismissSearch_afterTappingSearchFieldOnPhotoBoothDetail_keepsDetail() {
        let store = makeStore()
        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)
        store.send(.didTapSearchField)

        store.send(.photoBoothSearchAction(.dismissSearch))

        #expect(store.selectedBooth == searchedPhotoBooth)
        #expect(store.appliedSearchQuery?.rawValue == photoBoothCandidate.keyword)
    }

    @Test(
        "지역이나 여러 지점으로 나온 부스처럼 결과 시트로 보여 준 검색은 상세를 닫으면 결과 시트로 돌아간다",
        arguments: [false, true]
    )
    func didTapCloseDetail_afterSearchResultSheet_returnsToSearchResult(isPhotoBoothCandidate: Bool) {
        let store = makeStore()
        selectSearchResultSheet(in: store, isPhotoBoothCandidate: isPhotoBoothCandidate)
        store.send(.didTapBooth(searchedPhotoBooth))

        store.send(.didTapCloseDetail)

        #expect(store.isSearchPresented == false)
        #expect(store.detent == MapFeature.SheetStage.second.detent)
        #expect(store.photoBoothListState.isSearchResultPresented)
    }

    @Test(
        "결과 시트를 보다가 검색어를 눌러 검색 화면에 들어갔다가 나오면 검색을 끝내지 않는다",
        arguments: [false, true]
    )
    func dismissSearch_afterTappingSearchFieldOnSearchResult_keepsSearch(isPhotoBoothCandidate: Bool) {
        let store = makeStore()
        selectSearchResultSheet(in: store, isPhotoBoothCandidate: isPhotoBoothCandidate)
        store.send(.didTapSearchField)

        store.send(.photoBoothSearchAction(.dismissSearch))

        #expect(store.appliedSearchQuery?.rawValue == searchResultSheetCandidate(isPhotoBoothCandidate: isPhotoBoothCandidate).keyword)
        #expect(store.photoBoothListState.isSearchResultPresented)
    }

    @Test("부스 하나를 바로 고른 뒤 지역으로 다시 검색하면 상세를 닫을 때 결과 시트로 돌아간다")
    func didTapCloseDetail_afterResearchingRegionFromSinglePhotoBooth_returnsToSearchResult() {
        let store = makeStore()
        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)
        store.send(.didTapSearchField)
        selectSearchResult(regionCandidate, result: regionResult, in: store)
        store.send(.didTapBooth(searchedPhotoBooth))

        store.send(.didTapCloseDetail)

        #expect(store.isSearchPresented == false)
        #expect(store.detent == MapFeature.SheetStage.second.detent)
    }

    @Test("부스 하나를 바로 고른 검색이라도 열린 상세가 없으면 빈 지도를 눌러도 검색 화면을 열지 않는다")
    func didTapCloseDetail_withoutDetailAfterSinglePhotoBoothSearch_keepsMap() {
        let store = makeStore()
        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)
        // 검색 화면을 거치지 않고 상세만 닫힌 상태를 직접 만듭니다.
        store.send(.binding(.set(\.selectedBooth, nil)))

        store.send(.didTapCloseDetail)

        #expect(store.isSearchPresented == false)
    }

    @Test(
        "검색 결과를 보는 중에 현위치 버튼을 누르면 검색과 시트 높이를 그대로 두고, 위치를 따라가도 검색을 유지한다",
        arguments: [false, true]
    )
    func didTapCurrentLocationButton_whileSearching_keepsSearch(isPhotoBoothCandidate: Bool) {
        let store = makeStore()
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        selectSearchResultSheet(in: store, isPhotoBoothCandidate: isPhotoBoothCandidate)

        store.send(.didTapCurrentLocationButton)
        store.send(.updateUserLocation(.success(userLocation)))

        #expect(store.appliedSearchQuery?.rawValue == searchResultSheetCandidate(isPhotoBoothCandidate: isPhotoBoothCandidate).keyword)
        #expect(store.photoBoothListState.isSearchResultPresented)
        #expect(store.detent == MapFeature.SheetStage.second.detent)
        #expect(store.isUserTrackingMode)
        #expect(store.cameraMoveRequest.coordinate == userCoordinate)
    }

    @Test("검색 중이 아니면 현위치 버튼을 누를 때 시트를 처음 높이로 내린다")
    func didTapCurrentLocationButton_withoutSearch_resetsSheet() {
        let store = makeStore()
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        store.send(.binding(.set(\.detent, MapFeature.SheetStage.second.detent)))

        store.send(.didTapCurrentLocationButton)

        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.isUserTrackingMode)
    }

    @Test("위치 권한을 받으면 검색 중이 아닐 때 상세를 닫고 시트를 처음 높이로 내린 뒤 현위치를 따라간다")
    func updateLocationAuthorization_withoutSearch_returnsToMapModeAndFollowsUserLocation() {
        let store = makeStore()
        store.send(.didTapBooth(searchedPhotoBooth))
        store.send(.updateUserLocation(.success(userLocation)))

        store.send(.updateLocationAuthorization(.authorizedWhenInUse))

        #expect(store.selectedBooth == nil)
        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.isUserTrackingMode)
        #expect(store.cameraMoveRequest.coordinate == userCoordinate)
    }

    @Test("검색 결과를 보는 중에 위치 권한을 받으면 검색과 시트 높이를 그대로 두고 현위치를 따라간다")
    func updateLocationAuthorization_whileSearching_keepsSearchAndFollowsUserLocation() {
        let store = makeStore()
        store.send(.updateUserLocation(.success(userLocation)))
        selectSearchResultSheet(in: store, isPhotoBoothCandidate: false)

        store.send(.updateLocationAuthorization(.authorizedWhenInUse))

        #expect(store.appliedSearchQuery?.rawValue == regionCandidate.keyword)
        #expect(store.photoBoothListState.isSearchResultPresented)
        #expect(store.detent == MapFeature.SheetStage.second.detent)
        #expect(store.isUserTrackingMode)
        #expect(store.cameraMoveRequest.coordinate == userCoordinate)
    }

    @Test(
        "검색 결과를 보다가 다른 탭에서 돌아오면 검색을 끝내고 상세·시트 높이와 탭·필터를 지도 탭 첫 진입 값으로 되돌린다",
        arguments: [false, true]
    )
    func didEnterTab_whileSearching_endsSearchAndResetsToInitialValues(isSinglePhotoBoothSearch: Bool) {
        let store = makeStore()
        if isSinglePhotoBoothSearch {
            // 부스를 바로 고른 검색은 탭과 필터를 그대로 두므로, 저장한 포토부스 탭·포토이즘 필터·하트가 켜진 채로 남습니다.
            selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)
        } else {
            selectSearchResultSheet(in: store, isPhotoBoothCandidate: false)
            store.send(.photoBoothListAction(.selectFilterOption(life4cut)))
            store.send(.didTapFavoriteMarkerFilterButton)
        }

        store.send(.didEnterTab)

        #expect(store.appliedSearchQuery == nil)
        #expect(store.isSinglePhotoBoothSearchApplied == false)
        #expect(store.selectedBooth == nil)
        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.photoBoothListState.isSearchResultPresented == false)
        #expect(store.photoBoothListState.selectedTab == .nearby)
        #expect(store.photoBoothListState.filteredBrands.isEmpty)
        #expect(store.isFavoriteMarkerFilterEnabled == false)
    }

    @Test("검색 중이 아니면 다른 탭에서 돌아올 때 탭·필터·하트는 그대로 두고, 위치 권한이 있으면 상세를 닫고 시트를 처음 높이로 내린다")
    func didEnterTab_withoutSearch_keepsTabAndFilters() {
        let store = makeStore()
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        store.send(.didTapBooth(searchedPhotoBooth))

        store.send(.didEnterTab)

        #expect(store.selectedBooth == nil)
        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.photoBoothListState.selectedTab == .favorite)
        #expect(store.photoBoothListState.filteredBrands == [photoism])
        #expect(store.isFavoriteMarkerFilterEnabled)
    }

    @Test("위치 권한이 없으면 검색 중이 아닐 때 다른 탭에서 돌아와도 상세와 시트 높이를 그대로 둔다")
    func didEnterTab_withoutLocationAuthorization_keepsDetail() {
        let store = makeStore()
        store.send(.updateLocationAuthorization(.denied))
        store.send(.didTapBooth(searchedPhotoBooth))

        store.send(.didEnterTab)

        #expect(store.selectedBooth == searchedPhotoBooth)
        #expect(store.detent == MapFeature.SheetStage.photoBoothSelected.detent)
    }

    @Test("지도가 보이는 동안 같은 위치 권한을 다시 받으면 첫 지도 화면을 다시 탐색하지 않고, 지도가 다시 보인 뒤 처음 받은 권한으로는 다시 탐색한다")
    func updateLocationAuthorization_exploresOnlyAfterAppearOrChange() {
        let store = makeAppearableStore()
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        store.send(.updateUserLocation(.success(userLocation)))
        store.send(.mapLoaded(bounds(centeredAt: userCoordinate), zoomLevel: 14))
        #expect(store.initialExplorationState == .completed)

        // 지도가 보이는 동안 같은 권한을 다시 받아도 보고 있던 상세를 닫거나 첫 지도 화면을 다시 탐색하지 않습니다.
        store.send(.didTapBooth(searchedPhotoBooth))
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        #expect(store.initialExplorationState == .completed)
        #expect(store.selectedBooth == searchedPhotoBooth)

        // 다시 그린 지도가 시트 높이를 반영한 뒤에 탐색하도록, 지도가 보인 것만으로는 탐색하지 않고 다음 권한을 기다립니다.
        store.send(.onAppear)
        #expect(store.initialExplorationState == .completed)

        // 지도가 보인 뒤 처음 받은 권한으로 상세를 닫고 현위치로 돌아가 첫 지도 화면을 다시 탐색합니다.
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        #expect(store.initialExplorationState == .waitingForUserLocation)
        #expect(store.selectedBooth == nil)
        #expect(store.isUserTrackingMode)
        #expect(store.cameraMoveRequest.coordinate == userCoordinate)
    }

    @Test("위치 권한이 없으면 지도가 다시 보인 뒤 처음 받은 권한으로 기본 위치 영역을 다시 조회하고, 상세는 그대로 둔다")
    func updateLocationAuthorization_afterAppear_withoutLocationAuthorization_refetchesDefaultArea() {
        let store = makeAppearableStore()
        let defaultCoordinate = PhotoBoothSearchFeature.Constants.defaultDistanceOrigin
        store.send(.updateLocationAuthorization(.denied))
        store.send(.mapLoaded(bounds(centeredAt: defaultCoordinate), zoomLevel: 14))
        #expect(store.initialExplorationState == .completed)
        let fetchGeneration = store.photoBoothFetchContext.generation

        // 지도가 보이는 동안 같은 권한을 다시 받아도 기본 위치 영역을 다시 조회하지 않습니다.
        store.send(.updateLocationAuthorization(.denied))
        #expect(store.photoBoothFetchContext.generation == fetchGeneration)

        store.send(.didTapBooth(searchedPhotoBooth))
        store.send(.onAppear)
        store.send(.updateLocationAuthorization(.denied))

        #expect(store.photoBoothFetchContext.generation == fetchGeneration + 1)
        #expect(store.selectedBooth == searchedPhotoBooth)
    }

    @Test("영역 조회는 위치 권한이 있고 현재 위치를 받았을 때만 그 위치를 넘기고, 권한을 거두면 받아 둔 위치가 있어도 넘기지 않는다")
    func fetchPhotoBooths_passesUserCoordinateOnlyWithLocationAuthorization() async {
        let requestedCoordinates = LockIsolated<[GeographicCoordinate?]>([])
        let store = makeStore {
            $0.photoBoothClient.fetchPhotoBooths = { _, userCoordinate in
                requestedCoordinates.withValue { $0.append(userCoordinate) }
                return AsyncThrowingStream { $0.finish() }
            }
        }

        // 현재 위치를 받기 전에는 지도 중심으로 대신하지 않고 위치 없이 조회합니다.
        await store.send(.fetchPhotoBooths(bounds: gangnamBounds)).finish()
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        store.send(.updateUserLocation(.success(userLocation)))
        await store.send(.fetchPhotoBooths(bounds: gangnamBounds)).finish()
        store.send(.updateLocationAuthorization(.denied))
        await store.send(.fetchPhotoBooths(bounds: gangnamBounds)).finish()

        #expect(requestedCoordinates.value == [nil, userCoordinate, nil])
    }

    @Test("검색 화면을 띄운 채로 탭이 바뀌었다가 돌아오면 검색 화면을 닫고 검색어를 비운다")
    func didEnterTab_whileSearchPresented_dismissesSearch() {
        let store = makeStore()
        store.send(.didTapSearchField)
        store.send(.photoBoothSearchAction(.binding(.set(\.searchText, "홍대"))))

        store.send(.didEnterTab)

        #expect(store.isSearchPresented == false)
        #expect(store.photoBoothSearchState.searchText.isEmpty)
        #expect(store.photoBoothSearchState.mode == .inactive)
    }

    @Test("지역·역 검색 결과가 0곳이면 결과 없음 높이로 올리고, 그 동안에는 두 번째 높이 대신 결과 없음 높이로 끌어 맞춘다")
    func emptySearchResult_usesEmptySearchResultHeight() {
        let store = makeStore()
        #expect(store.sheetDetents == MapFeature.SheetStage.detents(isSearchResultMessagePresented: false))

        selectSearchResult(regionCandidate, result: PhotoBoothSearchResult(photoBooths: [], brandFilters: []), in: store)

        #expect(store.detent == MapFeature.SheetStage.emptySearchResult.detent)
        #expect(store.sheetDetents.contains(MapFeature.SheetStage.emptySearchResult.detent))
        #expect(store.sheetDetents.contains(MapFeature.SheetStage.second.detent) == false)

        // 빈 지도를 눌러도 결과 없음 높이를 그대로 둡니다.
        store.send(.didTapCloseDetail)
        #expect(store.detent == MapFeature.SheetStage.emptySearchResult.detent)

        store.send(.didTapClearSearchButton)
        #expect(store.sheetDetents == MapFeature.SheetStage.detents(isSearchResultMessagePresented: false))
    }

    @Test("검색 결과가 있으면 지금처럼 두 번째 높이로 보여 주고 끌어 맞추는 높이도 바꾸지 않는다")
    func searchResult_withPhotoBooths_keepsSecondHeight() {
        let store = makeStore()

        selectSearchResult(regionCandidate, result: regionResult, in: store)

        #expect(store.detent == MapFeature.SheetStage.second.detent)
        #expect(store.sheetDetents == MapFeature.SheetStage.detents(isSearchResultMessagePresented: false))
    }

    @Test(
        "검색 결과가 오면 목록 계산을 기다리지 않고 결과 목록을 바로 채워, 결과가 있는데 0곳으로 보이는 순간이 없다",
        arguments: [false, true]
    )
    func searchResultResponse_fillsVisibleBoothsImmediately(isPhotoBoothCandidate: Bool) {
        let store = makeStore()

        selectSearchResultSheet(in: store, isPhotoBoothCandidate: isPhotoBoothCandidate)

        // 응답을 반영한 직후라 목록 계산 이펙트는 아직 끝나지 않았습니다.
        let result = isPhotoBoothCandidate ? multiplePhotoBoothResult : regionResult
        #expect(Array(store.photoBoothListState.visibleBooths) == result.photoBooths)
        #expect(store.isSearchResultMessagePresented == false)
    }

    @Test("검색을 시작하기 전에 시작한 배경 계산이 늦게 끝나면 검색 결과를 덮지 않고, 검색 중에 시작한 계산은 반영한다")
    func didFinishBackgroundCalculation_startedBeforeSearch_isIgnored() {
        let store = makeStore()
        // 후보를 고르기 전에 시작한 계산은 그때의 검색 차수를 들고 있습니다.
        let generationBeforeSearch = store.searchResultFetchGeneration
        selectSearchResult(regionCandidate, result: regionResult, in: store)

        let staleBooth = makePhotoBooth(id: "9")
        store.send(.didFinishBackgroundCalculation(
            map: .init(photoBooths: [staleBooth]),
            list: [staleBooth],
            favoriteList: [],
            distances: [:],
            sortCoordinate: store.photoBoothListState.favoriteSortCoordinate,
            sortOrder: store.photoBoothListState.favoriteSortOrder,
            searchResultFetchGeneration: generationBeforeSearch
        ))

        #expect(Array(store.photoBoothListState.visibleBooths) == regionResult.photoBooths)
        #expect(store.visiblePhotoBooths[id: staleBooth.id] == nil)

        let currentBooth = makePhotoBooth(id: "8")
        store.send(.didFinishBackgroundCalculation(
            map: .init(photoBooths: [currentBooth]),
            list: [currentBooth],
            favoriteList: [],
            distances: [:],
            sortCoordinate: store.photoBoothListState.favoriteSortCoordinate,
            sortOrder: store.photoBoothListState.favoriteSortOrder,
            searchResultFetchGeneration: store.searchResultFetchGeneration
        ))

        #expect(Array(store.photoBoothListState.visibleBooths) == [currentBooth])
        #expect(store.visiblePhotoBooths[id: currentBooth.id] != nil)
    }

    @Test("같은 부스를 다시 골라도 새 이동 요청을 만들어, 지도를 옮긴 뒤에도 그 부스로 다시 옮긴다")
    func selectingSamePhotoBoothAgain_issuesNewMoveRequest() {
        let store = makeStore()
        store.send(.didTapBooth(searchedPhotoBooth))
        let firstGeneration = store.cameraMoveRequest.generation

        store.send(.didTapBoothCard)

        #expect(store.cameraMoveRequest.generation == firstGeneration + 1)
        #expect(store.cameraMoveRequest.coordinate == searchedPhotoBooth.coordinate)
    }

    @Test("카메라가 멈춘 위치는 이동 요청에 되돌려 쓰지 않는다")
    func cameraStopped_keepsMoveRequest() {
        let store = makeStore()
        store.send(.didTapBooth(searchedPhotoBooth))
        let request = store.cameraMoveRequest
        let stoppedBounds = GeographicBoundingBox(minLatitude: 37.49, minLongitude: 127.02, maxLatitude: 37.50, maxLongitude: 127.03)

        store.send(.mapLoaded(stoppedBounds, zoomLevel: 14))
        store.send(.cameraMotionEnded(stoppedBounds, zoomLevel: 14))

        #expect(store.cameraMoveRequest == request)
        #expect(store.currentBounds == stoppedBounds)
    }

    @Test("지점 이동과 영역 맞춤 요청은 나중에 들어온 것만 남긴다")
    func moveAndFitRequests_keepOnlyLatest() {
        let store = makeStore()
        store.send(.didTapBooth(searchedPhotoBooth))
        selectSearchResult(regionCandidate, result: regionResult, in: store)
        #expect(store.cameraMoveRequest.coordinate == nil)
        #expect(store.cameraFitRequest.bounds != nil)

        store.send(.didTapBooth(searchedPhotoBooth))
        #expect(store.cameraMoveRequest.coordinate == searchedPhotoBooth.coordinate)
        #expect(store.cameraFitRequest.bounds == nil)
    }

    @Test("지역·역 후보를 고르면 검색 화면을 바로 닫고, 결과가 오기 전까지 결과 시트 높이에서 로딩을 띄운다")
    func didSelectCandidate_withRegion_dismissesSearchAndShowsLoading() {
        let store = makeStore()
        store.send(.didTapSearchField)

        selectCandidate(regionCandidate, in: store)

        #expect(store.isSearchPresented == false)
        #expect(store.appliedSearchQuery?.rawValue == regionCandidate.keyword)
        #expect(store.detent == MapFeature.SheetStage.second.detent)
        #expect(store.photoBoothListState.isSearchResultPresented)
        #expect(store.photoBoothListState.searchResultPhase == .loading)
        // 지역·역 검색 결과에는 기존 탭과 필터를 섞지 않습니다.
        #expect(store.photoBoothListState.selectedTab == .nearby)
        #expect(store.photoBoothListState.filteredBrands.isEmpty)
    }

    @Test("후보를 고르면 상단 검색 필드에 입력한 검색어 대신 고른 후보의 이름을 남기고, 검색 필드를 누르면 그 이름으로 다시 검색한다")
    func didSelectCandidate_appliesCandidateKeyword() {
        let store = makeStore()
        store.send(.didTapSearchField)
        store.send(.photoBoothSearchAction(.binding(.set(\.searchText, "강남"))))

        selectSearchResult(regionCandidate, result: regionResult, in: store)
        #expect(store.appliedSearchQuery?.rawValue == regionCandidate.keyword)

        store.send(.didTapSearchField)
        #expect(store.photoBoothSearchState.searchText == regionCandidate.keyword)
        #expect(store.photoBoothSearchState.query?.rawValue == regionCandidate.keyword)
    }

    @Test("포토부스 후보를 고르면 열려 있던 상세를 닫고, 결과가 오기 전까지 시트를 가장 낮은 높이에 두고 로딩을 띄운다")
    func didSelectCandidate_withPhotoBooth_showsLoadingAtLowestSheet() {
        let store = makeStore()
        store.send(.didTapBooth(searchedPhotoBooth))

        selectCandidate(photoBoothCandidate, in: store)

        #expect(store.selectedBooth == nil)
        #expect(store.detent == MapFeature.SheetStage.first.detent)
        #expect(store.photoBoothListState.isSearchResultPresented)
        #expect(store.photoBoothListState.searchResultPhase == .loading)
        // 부스를 바로 고른 검색은 지도에 한 지점만 찍으므로 탭과 필터를 그대로 둡니다.
        #expect(store.photoBoothListState.selectedTab == .favorite)
        #expect(store.photoBoothListState.filteredBrands == [photoism])
    }

    @Test("후보를 고르면 결과로 바뀔 기존 마커를 비우고, 진행 중이던 영역 조회가 늦게 보낸 부스는 반영하지 않는다")
    func didSelectCandidate_clearsMarkersAndIgnoresLateAreaFetch() {
        let store = makeStore()
        store.send(.fetchPhotoBooths(bounds: gangnamBounds))
        let areaFetchGeneration = store.photoBoothFetchContext.generation
        store.send(.photoBoothChunkLoaded([makePhotoBooth(id: "9")], generation: areaFetchGeneration))
        #expect(store.photoBooths.isEmpty == false)

        selectCandidate(regionCandidate, in: store)

        #expect(store.photoBooths.isEmpty)
        store.send(.photoBoothChunkLoaded([makePhotoBooth(id: "10")], generation: areaFetchGeneration))
        #expect(store.photoBooths.isEmpty)
    }

    @Test("후보를 고르면 지도가 부스 목록과 필터를 함께 조회하고, 검색 화면이 넘긴 기준 좌표로 조회한다")
    func didSelectCandidate_fetchesPhotoBoothsAndBrandFilters() async {
        let photoBoothRequests = LockIsolated<[PhotoBoothSearchCandidate]>([])
        let origins = LockIsolated<[GeographicCoordinate?]>([])
        let filterRequests = LockIsolated<[PhotoBoothSearchCandidate]>([])
        let result = regionResult
        let store = makeStore {
            $0.photoBoothClient.fetchSearchPhotoBooths = { candidate, origin in
                photoBoothRequests.withValue { $0.append(candidate) }
                origins.withValue { $0.append(origin) }
                return result.photoBooths
            }
            $0.photoBoothClient.fetchSearchBrandFilters = { candidate in
                filterRequests.withValue { $0.append(candidate) }
                return result.brandFilters
            }
        }

        await selectCandidate(regionCandidate, distanceOrigin: userCoordinate, isDistanceVisible: true, in: store).finish()

        // 요청 body가 같아 고른 후보 그대로 필터도 함께 조회합니다.
        #expect(photoBoothRequests.value == [regionCandidate])
        #expect(filterRequests.value == [regionCandidate])
        // 후보 목록과 결과 목록의 거리가 어긋나지 않도록 검색 화면이 고정한 기준 좌표로 조회합니다.
        #expect(origins.value == [userCoordinate])
        #expect(store.photoBoothListState.searchResultPhase == .loaded)
        #expect(Array(store.photoBooths) == result.photoBooths)
        #expect(store.photoBoothListState.searchResultBrandFilters == result.brandFilters)
    }

    @Test("결과를 조회하는 중에 다른 후보를 고르면 앞서 고른 후보의 응답은 버리고 나중에 고른 후보의 결과만 반영한다")
    func searchResultResponse_fromPreviousCandidate_isIgnored() {
        let store = makeStore()
        selectCandidate(regionCandidate, in: store)
        let previousGeneration = store.searchResultFetchGeneration
        selectCandidate(photoBoothCandidate, in: store)

        store.send(.searchResultResponse(.success(regionResult), candidate: regionCandidate, generation: previousGeneration))
        #expect(store.photoBoothListState.searchResultPhase == .loading)
        #expect(store.photoBooths.isEmpty)

        store.send(.searchResultResponse(
            .success(photoBoothResult),
            candidate: photoBoothCandidate,
            generation: store.searchResultFetchGeneration
        ))
        #expect(store.selectedBooth == searchedPhotoBooth)
        #expect(store.isSinglePhotoBoothSearchApplied)
    }

    @Test(
        "조회가 실패하면 검색어를 남긴 채 시트에 실패를 띄우고, 부스 후보든 지역 후보든 결과 없음과 같은 높이로 올린다",
        arguments: [false, true]
    )
    func searchResultResponse_withFailure_showsFailureInSheet(isPhotoBoothCandidate: Bool) {
        let store = makeStore()
        let candidate = isPhotoBoothCandidate ? photoBoothCandidate : regionCandidate
        selectCandidate(candidate, in: store)

        store.send(.searchResultResponse(.failure(.network), candidate: candidate, generation: store.searchResultFetchGeneration))

        #expect(store.photoBoothListState.isSearchResultPresented)
        #expect(store.photoBoothListState.searchResultPhase == .failure(.network))
        #expect(store.detent == MapFeature.SheetStage.emptySearchResult.detent)
        // 실패 문구를 보여 주는 동안에는 두 번째 높이 대신 결과 없음 높이로 끌어 맞춥니다.
        #expect(store.sheetDetents == MapFeature.SheetStage.detents(isSearchResultMessagePresented: true))
        // 상단 검색 필드를 누르면 고른 후보의 이름으로 검색 화면에 돌아가 다시 고를 수 있습니다.
        #expect(store.appliedSearchQuery?.rawValue == candidate.keyword)
    }

    @Test("조회가 실패한 뒤 지도에서 연 부스 상세를 닫으면 결과 없음 높이로 실패를 보여 준다")
    func didTapCloseDetail_afterSearchResultFailure_returnsToEmptySearchResultHeight() {
        let store = makeStore()
        selectCandidate(regionCandidate, in: store)
        store.send(.searchResultResponse(
            .failure(.network),
            candidate: regionCandidate,
            generation: store.searchResultFetchGeneration
        ))

        // 조회가 끝나면 화면 안의 즐겨찾기 마커를 다시 그리므로 눌러 상세를 열 수 있습니다.
        store.send(.didTapBooth(favoritePhotoBooth))
        #expect(store.selectedBooth == favoritePhotoBooth)
        #expect(store.detent == MapFeature.SheetStage.photoBoothSelected.detent)

        store.send(.didTapCloseDetail)
        #expect(store.selectedBooth == nil)
        #expect(store.detent == MapFeature.SheetStage.emptySearchResult.detent)
    }

    @Test("후보를 고르면 결과가 올 때까지 카메라가 움직여도 보고 있던 지역의 즐겨찾기 마커를 그리지 않고, 결과가 오면 결과와 함께 그린다")
    func didSelectCandidate_hidesFavoriteMarkersUntilResult() async {
        let store = makeStore()
        await showFavoritePhotoBooth(in: store)
        #expect(store.visiblePhotoBooths[id: favoritePhotoBooth.id] != nil)

        selectCandidate(regionCandidate, in: store)
        #expect(store.visiblePhotoBooths.isEmpty)

        // 후보를 고르며 바뀐 시트 높이로 인셋이 바뀌거나 지도를 옮기면 카메라 이벤트가 옵니다.
        let viewportBounds = bounds(centeredAt: favoritePhotoBooth.coordinate)
        await store.send(.cameraMotionChanged(viewportBounds, zoomLevel: 14)).finish()
        await store.send(.cameraMotionEnded(viewportBounds, zoomLevel: 14)).finish()
        #expect(store.visiblePhotoBooths.isEmpty)

        await store.send(.searchResultResponse(
            .success(regionResult),
            candidate: regionCandidate,
            generation: store.searchResultFetchGeneration
        )).finish()
        #expect(store.visiblePhotoBooths[id: searchedPhotoBooth.id] != nil)
        #expect(store.visiblePhotoBooths[id: favoritePhotoBooth.id] != nil)
    }

    @Test("후보를 고른 뒤 조회가 실패하면 결과를 기다리는 동안 그리지 않던 즐겨찾기 마커를 다시 그린다")
    func searchResultResponse_withFailure_showsFavoriteMarkersAgain() async {
        let store = makeStore()
        await showFavoritePhotoBooth(in: store)
        selectCandidate(regionCandidate, in: store)
        #expect(store.visiblePhotoBooths.isEmpty)

        await store.send(.searchResultResponse(
            .failure(.network),
            candidate: regionCandidate,
            generation: store.searchResultFetchGeneration
        )).finish()

        #expect(Array(store.visiblePhotoBooths) == [favoritePhotoBooth])
    }

    @Test("검색 결과를 보는 동안에는 즐겨찾기 마커 필터 버튼을 숨기고, 검색을 끝내면 다시 보여 준다", arguments: [false, true])
    func isFavoriteMarkerFilterButtonVisible_isFalseWhileSearchIsApplied(isPhotoBoothCandidate: Bool) {
        let store = makeStore()
        #expect(store.isFavoriteMarkerFilterButtonVisible)

        // 결과를 기다리는 동안에도 검색 결과를 보는 중이라 숨깁니다.
        selectCandidate(isPhotoBoothCandidate ? photoBoothCandidate : regionCandidate, in: store)
        #expect(store.isFavoriteMarkerFilterButtonVisible == false)

        store.send(.didTapClearSearchButton)
        #expect(store.isFavoriteMarkerFilterButtonVisible)
    }

    @Test(
        "위치를 모른 채 고른 후보의 결과는 결과 목록과 부스 상세에 거리를 표기하지 않고, 검색을 끝내면 부스 상세에 다시 표기한다",
        arguments: [false, true], [false, true]
    )
    func searchResultDistance_followsDistanceVisibilityOfSearch(isPhotoBoothCandidate: Bool, isDistanceVisible: Bool) {
        let store = makeStore()
        let candidate = isPhotoBoothCandidate ? photoBoothCandidate : regionCandidate
        let result = isPhotoBoothCandidate ? photoBoothResult : regionResult
        selectCandidate(candidate, isDistanceVisible: isDistanceVisible, in: store)
        store.send(.searchResultResponse(.success(result), candidate: candidate, generation: store.searchResultFetchGeneration))
        // 부스를 바로 고른 검색은 결과가 오면 상세를 띄우고, 지역 검색은 결과 목록에서 부스를 골라 상세를 엽니다.
        if isPhotoBoothCandidate == false {
            store.send(.photoBoothListAction(.didTapBooth(searchedPhotoBooth)))
        }

        #expect(store.selectedBooth == searchedPhotoBooth)
        #expect(store.photoBoothListState.isSearchResultDistanceVisible == isDistanceVisible)
        #expect(store.isSelectedBoothDistanceVisible == isDistanceVisible)

        // 검색을 끝내면 지도 영역 조회의 거리로 돌아가므로 다시 표기합니다.
        store.send(.didTapClearSearchButton)
        #expect(store.isSelectedBoothDistanceVisible)
    }

    @Test("필터 조회가 실패하면 부스 목록도 반영하지 않고 시트에 실패를 띄운다")
    func didSelectCandidate_whenBrandFilterFails_showsFailure() async {
        struct BrandFilterError: Error {}
        let photoBooths = regionResult.photoBooths
        let store = makeStore {
            $0.photoBoothClient.fetchSearchPhotoBooths = { _, _ in photoBooths }
            $0.photoBoothClient.fetchSearchBrandFilters = { _ in throw BrandFilterError() }
        }

        await selectCandidate(regionCandidate, in: store).finish()

        #expect(store.photoBoothListState.searchResultPhase == .failure(.unknown))
        #expect(store.photoBooths.isEmpty)
    }

    @Test("결과를 조회하는 중에 검색을 끝내면 늦게 온 응답을 반영하지 않는다")
    func didTapClearSearchButton_whileFetchingSearchResult_ignoresLateResponse() {
        let store = makeStore()
        selectCandidate(regionCandidate, in: store)
        let generation = store.searchResultFetchGeneration

        store.send(.didTapClearSearchButton)
        store.send(.searchResultResponse(.success(regionResult), candidate: regionCandidate, generation: generation))

        #expect(store.appliedSearchQuery == nil)
        #expect(store.photoBoothListState.isSearchResultPresented == false)
        #expect(store.photoBooths.isEmpty)
    }

    @Test("결과를 조회하는 중에 다른 탭에서 돌아오면 첫 지도 화면으로 되돌리고 늦게 온 응답을 반영하지 않는다")
    func didEnterTab_whileFetchingSearchResult_ignoresLateResponse() {
        let store = makeStore()
        selectCandidate(regionCandidate, in: store)
        let generation = store.searchResultFetchGeneration

        store.send(.didEnterTab)
        store.send(.searchResultResponse(.success(regionResult), candidate: regionCandidate, generation: generation))

        #expect(store.appliedSearchQuery == nil)
        #expect(store.photoBoothListState.isSearchResultPresented == false)
        #expect(store.photoBoothListState.searchResultPhase == .loaded)
        #expect(store.photoBooths.isEmpty)
    }

    @Test("로딩 중에 현위치 버튼으로 위치를 따라가도, 결과가 오면 추적을 끄고 결과에 맞춰 카메라를 옮긴다")
    func searchResultResponse_afterFollowingUserLocation_movesCameraToResult() {
        let store = makeStore()
        store.send(.updateLocationAuthorization(.authorizedWhenInUse))
        store.send(.updateUserLocation(.success(userLocation)))
        selectCandidate(regionCandidate, in: store)
        store.send(.didTapCurrentLocationButton)
        #expect(store.isUserTrackingMode)

        store.send(.searchResultResponse(.success(regionResult), candidate: regionCandidate, generation: store.searchResultFetchGeneration))

        #expect(store.isUserTrackingMode == false)
        #expect(store.cameraFitRequest.bounds != nil)
        #expect(store.cameraMoveRequest.coordinate == nil)
    }

    @Test("로딩 중에 검색 화면을 다시 열어도 조회를 이어 가고, 결과가 오면 검색 화면은 그대로 둔 채 지도에 반영한다")
    func searchResultResponse_whileSearchReopened_keepsSearchPresented() {
        let store = makeStore()
        selectCandidate(regionCandidate, in: store)
        store.send(.didTapSearchField)

        store.send(.searchResultResponse(.success(regionResult), candidate: regionCandidate, generation: store.searchResultFetchGeneration))

        #expect(store.isSearchPresented)
        #expect(store.photoBoothListState.searchResultPhase == .loaded)
        #expect(Array(store.photoBooths) == regionResult.photoBooths)
    }

    @Test("지도를 탐색하는 중에 마커나 목록에서 부스를 고르면 부스 선택 이벤트에 지도 출처를 남긴다")
    func didTapBooth_withoutSearch_logsBoothSelectFromMap() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)

        await store.send(.didTapBooth(searchedPhotoBooth)).finish()
        await store.send(.photoBoothListAction(.didTapBooth(searchedPhotoBooth))).finish()

        #expect(events.value == [
            .boothSelect(brandName: life4cut.name, brandID: life4cut.id, entryPoint: .map, source: .map),
            .boothSelect(brandName: life4cut.name, brandID: life4cut.id, entryPoint: .bottomSheet, source: .map)
        ])
    }

    @Test(
        "검색 결과를 보는 동안 마커나 목록에서 부스를 고르면 검색 출처를 남기고, 검색을 끝낸 뒤에는 다시 지도 출처를 남긴다",
        arguments: [false, true]
    )
    func didTapBooth_whileSearching_logsBoothSelectFromSearch(isPhotoBoothCandidate: Bool) async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)
        selectSearchResultSheet(in: store, isPhotoBoothCandidate: isPhotoBoothCandidate)

        await store.send(.didTapBooth(searchedPhotoBooth)).finish()
        await store.send(.photoBoothListAction(.didTapBooth(searchedPhotoBooth))).finish()
        store.send(.didTapClearSearchButton)
        await store.send(.didTapBooth(searchedPhotoBooth)).finish()

        #expect(events.value == [
            .boothSelect(brandName: life4cut.name, brandID: life4cut.id, entryPoint: .map, source: .search),
            .boothSelect(brandName: life4cut.name, brandID: life4cut.id, entryPoint: .bottomSheet, source: .search),
            .boothSelect(brandName: life4cut.name, brandID: life4cut.id, entryPoint: .map, source: .map)
        ])
    }

    @Test("결과 조회가 실패한 뒤 다시 그린 즐겨찾기 마커를 고르면, 검색어는 남아 있어도 결과가 적용되지 않았으므로 지도 출처를 남긴다")
    func didTapBooth_afterSearchResultFailure_logsBoothSelectFromMap() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)
        await showFavoritePhotoBooth(in: store)
        selectCandidate(regionCandidate, in: store)
        await store.send(.searchResultResponse(
            .failure(.network),
            candidate: regionCandidate,
            generation: store.searchResultFetchGeneration
        )).finish()
        #expect(store.appliedSearchQuery != nil)
        #expect(store.visiblePhotoBooths[id: favoritePhotoBooth.id] != nil)

        await store.send(.didTapBooth(favoritePhotoBooth)).finish()

        #expect(events.value == [.boothSelect(brandName: photoism.name, brandID: photoism.id, entryPoint: .map, source: .map)])
    }

    @Test("지도 부스에 있는 즐겨찾기 부스는 마커도 그 부스의 거리를 그대로 두고 하트만 켜며, 하트 필터를 켜도 꺼도 같다")
    func favoriteMarker_inMapBooths_keepsDistance() async {
        let store = makeStore()
        store.send(.fetchPhotoBooths(bounds: gangnamBounds))
        await store.send(.photoBoothChunkLoaded(
            [regionFavoritePhotoBooth],
            generation: store.photoBoothFetchContext.generation
        )).finish()

        // 하트 필터가 켜져 있어 지도 부스는 그리지 않고 즐겨찾기만 그리지만, 같은 부스의 거리는 지도 부스에서 가져옵니다.
        await showFavoritePhotoBooth(in: store)
        #expect(store.isFavoriteMarkerFilterEnabled)
        #expect(store.visiblePhotoBooths[id: favoritePhotoBooth.id]?.nearbyDistance == regionFavoritePhotoBooth.nearbyDistance)
        #expect(store.visiblePhotoBooths[id: favoritePhotoBooth.id]?.isFavorite == true)

        // 하트 필터를 끄면 지도 부스를 먼저 그리고 즐겨찾기로 덮지만, 거리는 그대로입니다.
        await store.send(.didTapFavoriteMarkerFilterButton).finish()
        #expect(store.isFavoriteMarkerFilterEnabled == false)
        let marker = store.visiblePhotoBooths[id: favoritePhotoBooth.id]
        #expect(marker?.nearbyDistance == regionFavoritePhotoBooth.nearbyDistance)
        #expect(marker?.isFavorite == true)

        // 마커를 누르면 그 마커의 부스로 카드를 엽니다.
        if let marker { store.send(.didTapBooth(marker)) }
        #expect(store.selectedBooth?.nearbyDistance == regionFavoritePhotoBooth.nearbyDistance)
    }

    @Test("지역 목록 부스에 하트를 누르면 즐겨찾기 목록에는 거리 없이 담고, 응답 전에 즐겨찾기를 다시 받아 합쳐도 거리를 두지 않는다")
    func didTapFavorite_onRegionBooth_addsFavoriteWithoutDistance() async {
        let store = makeStore {
            // 하트 요청의 응답을 붙잡아 두어, 즐겨찾기를 다시 받을 때 아직 끝나지 않은 변경으로 남깁니다.
            $0.photoBoothClient.updatePhotoBoothFavorite = { _, _ in try await Task.sleep(for: .seconds(60)) }
        }
        store.send(.fetchPhotoBooths(bounds: gangnamBounds))
        await store.send(.photoBoothChunkLoaded(
            [regionFavoritePhotoBooth],
            generation: store.photoBoothFetchContext.generation
        )).finish()

        store.send(.didTapFavorite(regionFavoritePhotoBooth))
        #expect(store.photoBoothListState.favoriteBooths[id: regionFavoritePhotoBooth.id]?.isFavorite == true)
        #expect(store.photoBoothListState.favoriteBooths[id: regionFavoritePhotoBooth.id]?.nearbyDistance == nil)
        // 지역 목록 부스의 거리는 그대로 둡니다.
        #expect(store.photoBooths[id: regionFavoritePhotoBooth.id]?.nearbyDistance == regionFavoritePhotoBooth.nearbyDistance)

        await store.send(.favoritePhotoBoothsResponse(.success([]), generation: store.favoriteFetchGeneration)).finish()
        #expect(store.photoBoothListState.favoriteBooths[id: regionFavoritePhotoBooth.id]?.isFavorite == true)
        #expect(store.photoBoothListState.favoriteBooths[id: regionFavoritePhotoBooth.id]?.nearbyDistance == nil)
    }

    @Test("즐겨찾기가 화면을 드나들면 화면 안의 마커만 그리되 배치 좌표는 그대로 두며, 하트 필터를 켜도 꺼도 같다", arguments: [true, false])
    func favoriteMarker_crossingViewport_keepsLayoutCoordinates(isFavoriteMarkerFilterEnabled: Bool) async {
        let store = makeStore()
        // 즐겨찾기 부스의 약 1m 북쪽에 있어 지도에서 겹치는 부스입니다.
        let neighbor = PhotoBooth(
            id: "neighbor",
            brand: photoism,
            name: "이웃점",
            coordinate: .init(
                latitude: favoritePhotoBooth.coordinate.latitude + 0.00001,
                longitude: favoritePhotoBooth.coordinate.longitude
            ),
            address: "주소",
            isFavorite: isFavoriteMarkerFilterEnabled
        )
        let wholeBounds = bounds(centeredAt: favoritePhotoBooth.coordinate)
        // 두 부스 사이가 화면의 아래쪽 경계라 이웃 부스만 화면 안에 있습니다.
        let neighborOnlyBounds = GeographicBoundingBox(
            minLatitude: favoritePhotoBooth.coordinate.latitude + 0.000005,
            minLongitude: wholeBounds.minLongitude,
            maxLatitude: wholeBounds.maxLatitude,
            maxLongitude: wholeBounds.maxLongitude
        )
        let expectedCoordinates = [
            favoritePhotoBooth.id: favoritePhotoBooth.coordinate,
            neighbor.id: neighbor.coordinate
        ]

        if isFavoriteMarkerFilterEnabled {
            await store.send(.cameraMotionEnded(wholeBounds, zoomLevel: 20)).finish()
            await store.send(.favoritePhotoBoothsResponse(
                .success([favoritePhotoBooth, neighbor]),
                generation: store.favoriteFetchGeneration
            )).finish()
        } else {
            await store.send(.didTapFavoriteMarkerFilterButton).finish()
            store.send(.fetchPhotoBooths(bounds: gangnamBounds))
            await store.send(.photoBoothChunkLoaded([neighbor], generation: store.photoBoothFetchContext.generation)).finish()
            #expect(store.markerLayoutCoordinates == [neighbor.id: neighbor.coordinate])
            await showFavoritePhotoBooth(in: store)
        }
        #expect(store.isFavoriteMarkerFilterEnabled == isFavoriteMarkerFilterEnabled)
        #expect(Set(store.visiblePhotoBooths.ids) == [favoritePhotoBooth.id, neighbor.id])
        #expect(store.markerLayoutCoordinates == expectedCoordinates)

        await store.send(.cameraMotionChanged(neighborOnlyBounds, zoomLevel: 20)).finish()
        #expect(Array(store.visiblePhotoBooths.ids) == [neighbor.id])
        #expect(store.markerLayoutCoordinates == expectedCoordinates)

        await store.send(.cameraMotionEnded(neighborOnlyBounds, zoomLevel: 20)).finish()
        #expect(Array(store.visiblePhotoBooths.ids) == [neighbor.id])
        #expect(store.markerLayoutCoordinates == expectedCoordinates)

        await store.send(.cameraMotionEnded(wholeBounds, zoomLevel: 20)).finish()
        #expect(Set(store.visiblePhotoBooths.ids) == [favoritePhotoBooth.id, neighbor.id])
        #expect(store.markerLayoutCoordinates == expectedCoordinates)
    }

    @Test("영역 조회 결과를 나눠 받아도 화면 밖 즐겨찾기의 배치 좌표를 남긴다")
    func photoBoothChunks_keepOffscreenFavoriteLayoutCoordinates() async {
        let store = makeStore()
        let coordinate = favoritePhotoBooth.coordinate
        let chunks = ["first", "second"].map {
            PhotoBooth(id: $0, brand: photoism, name: $0, coordinate: coordinate, address: "주소")
        }
        await showFavoritePhotoBooth(in: store)
        await store.send(.didTapFavoriteMarkerFilterButton).finish()
        // 즐겨찾기가 화면 밖으로 나가도록 지도를 옮깁니다.
        await store.send(.cameraMotionEnded(
            bounds(centeredAt: .init(latitude: coordinate.latitude + 1, longitude: coordinate.longitude)),
            zoomLevel: 14
        )).finish()

        store.send(.fetchPhotoBooths(bounds: gangnamBounds))
        for chunk in chunks {
            await store.send(.photoBoothChunkLoaded([chunk], generation: store.photoBoothFetchContext.generation)).finish()
        }

        #expect(Array(store.visiblePhotoBooths.ids) == chunks.map(\.id))
        #expect(Set(store.markerLayoutCoordinates.keys) == Set(chunks.map(\.id) + [favoritePhotoBooth.id]))
    }

    @Test("그리지 않기로 한 즐겨찾기는 배치 좌표에도 담지 않는다")
    func layoutCoordinates_excludeHiddenFavorites() async {
        let store = makeStore()
        let otherBrandFavorite = PhotoBooth(
            id: "other-brand",
            brand: life4cut,
            name: "다른 브랜드점",
            coordinate: favoritePhotoBooth.coordinate,
            address: "주소",
            isFavorite: true
        )
        await store.send(.cameraMotionEnded(bounds(centeredAt: favoritePhotoBooth.coordinate), zoomLevel: 20)).finish()
        await store.send(.favoritePhotoBoothsResponse(
            .success([favoritePhotoBooth, otherBrandFavorite]),
            generation: store.favoriteFetchGeneration
        )).finish()
        // 브랜드 필터에 맞지 않는 즐겨찾기는 자리를 차지하지 않습니다.
        #expect(Array(store.markerLayoutCoordinates.keys) == [favoritePhotoBooth.id])

        // 후보를 고르고 결과를 기다리는 동안에는 즐겨찾기를 그리지 않습니다.
        selectCandidate(regionCandidate, in: store)
        #expect(store.markerLayoutCoordinates.isEmpty)
    }

    @Test("즐겨찾기 추가·해제 요청이 성공하면 부스 이름과 브랜드 이름에 브랜드 ID를 더해 남긴다")
    func updatePhotoBoothFavoriteResponse_success_logsFavoriteEventWithBrandID() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)

        await store.send(.updatePhotoBoothFavoriteResponse(photoBooth: searchedPhotoBooth, requestedValue: true, .success(()))).finish()
        await store.send(.updatePhotoBoothFavoriteResponse(photoBooth: searchedPhotoBooth, requestedValue: false, .success(()))).finish()

        #expect(events.value == [
            .boothFavoriteAdd(boothName: searchedPhotoBooth.name, brandName: life4cut.name, brandID: life4cut.id),
            .boothFavoriteRemove(boothName: searchedPhotoBooth.name, brandName: life4cut.name, brandID: life4cut.id)
        ])
    }

    @Test("부스 하나로 좁혀진 검색 결과는 상세를 바로 띄워도 부스 선택 이벤트를 보내지 않는다")
    func searchResultResponse_withSinglePhotoBooth_doesNotLogBoothSelect() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)
        selectCandidate(photoBoothCandidate, in: store)

        await store.send(.searchResultResponse(
            .success(photoBoothResult),
            candidate: photoBoothCandidate,
            generation: store.searchResultFetchGeneration
        )).finish()

        #expect(store.selectedBooth == searchedPhotoBooth)
        #expect(events.value.isEmpty)
    }

    @Test("지도 핀이나 목록에서 부스를 고르면 지점 상세를 연 것을 알린다")
    func didTapBooth_notifiesPhotoBoothDetailOpened() async {
        let openedPhotoBoothDetails = LockIsolated(0)
        let store = makeStore(openedPhotoBoothDetails: openedPhotoBoothDetails)

        await store.send(.didTapBooth(searchedPhotoBooth)).finish()
        await store.send(.photoBoothListAction(.didTapBooth(searchedPhotoBooth))).finish()

        #expect(openedPhotoBoothDetails.value == 2)
    }

    @Test("부스 하나로 좁혀진 검색 결과로 상세를 띄워도 지점 상세를 연 것을 알린다")
    func searchResultResponse_withSinglePhotoBooth_notifiesPhotoBoothDetailOpened() async {
        let openedPhotoBoothDetails = LockIsolated(0)
        let store = makeStore(openedPhotoBoothDetails: openedPhotoBoothDetails)
        selectCandidate(photoBoothCandidate, in: store)

        await store.send(.searchResultResponse(
            .success(photoBoothResult),
            candidate: photoBoothCandidate,
            generation: store.searchResultFetchGeneration
        )).finish()

        #expect(openedPhotoBoothDetails.value == 1)
    }

    @Test("이미 연 상세 카드를 눌러도 지점 상세를 새로 연 것으로 알리지 않는다")
    func didTapBoothCard_doesNotNotifyPhotoBoothDetailOpened() async {
        let openedPhotoBoothDetails = LockIsolated(0)
        let store = makeStore(openedPhotoBoothDetails: openedPhotoBoothDetails)
        await store.send(.didTapBooth(searchedPhotoBooth)).finish()

        await store.send(.didTapBoothCard).finish()

        #expect(openedPhotoBoothDetails.value == 1)
    }

    @Test("검색창을 눌러 닫혀 있던 검색 화면을 열면 검색 진입 이벤트를 보내고, 검색 화면이 열린 채로 다시 눌러도 더 보내지 않는다")
    func didTapSearchField_logsSearchViewOnlyWhenEnteringSearch() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)

        await store.send(.didTapSearchField).finish()
        await store.send(.didTapSearchField).finish()

        #expect(store.isSearchPresented)
        #expect(events.value == [.mapSearchView])
    }

    @Test("검색 결과를 보다가 검색어를 눌러 검색 화면으로 돌아가면 검색 중이므로 검색 진입 이벤트를 보내지 않는다", arguments: [false, true])
    func didTapSearchField_afterSearchResult_doesNotLogSearchView(isPhotoBoothCandidate: Bool) async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)
        selectSearchResultSheet(in: store, isPhotoBoothCandidate: isPhotoBoothCandidate)

        await store.send(.didTapSearchField).finish()

        #expect(store.isSearchPresented)
        #expect(events.value.isEmpty)
    }

    @Test("부스 하나를 바로 고른 검색에서 상세를 닫아 검색 화면으로 돌아가면 검색 진입 이벤트를 보내지 않는다")
    func didTapCloseDetail_afterSinglePhotoBoothSearch_doesNotLogSearchView() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeStore(events: events)
        selectSearchResult(photoBoothCandidate, result: photoBoothResult, in: store)

        await store.send(.didTapCloseDetail).finish()

        #expect(store.isSearchPresented)
        #expect(events.value.isEmpty)
    }

    @Test("지도 화면이 보일 때마다 화면 진입 이벤트를 보낸다")
    func onAppear_logsMapViewEveryTime() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeAppearableStore(events: events)

        await store.send(.onAppear).finish()
        await store.send(.onAppear).finish()

        #expect(events.value == [.mapView, .mapView])
    }

    @Test("앱을 실행한 뒤 처음 재탐색하면 첫 지도 화면에서 얼마나 옮겼든 비교할 직전 재탐색이 없어 지역 변경이 아니다")
    func didTapExploreHereButton_withoutPreviousReExplore_logsRegionUnchanged() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeExplorableStore(events: events)
        let defaultCoordinate = PhotoBoothSearchFeature.Constants.defaultDistanceOrigin
        store.send(.updateLocationAuthorization(.denied))
        store.send(.mapLoaded(bounds(centeredAt: defaultCoordinate), zoomLevel: 14))
        #expect(store.initialExplorationState == .completed)
        #expect(store.lastReExploredLocation == nil)

        store.send(.cameraMotionEnded(bounds(centeredAt: coordinate(movedNorthFrom: defaultCoordinate, by: 2_000)), zoomLevel: 14))
        await store.send(.didTapExploreHereButton).finish()

        #expect(regionChangedValues(in: events) == [false])
    }

    @Test(
        "직전 재탐색 위치에서 누른 순간의 줌에 맞는 기준 거리 이상 옮겨 재탐색하면 지역 변경으로 보낸다",
        arguments: [
            (zoomLevel: 18.0, distance: 350.0, isRegionChanged: true),
            (zoomLevel: 17.9, distance: 450.0, isRegionChanged: false),
            (zoomLevel: 16.0, distance: 550.0, isRegionChanged: true),
            (zoomLevel: 15.9, distance: 650.0, isRegionChanged: false),
            (zoomLevel: 14.0, distance: 750.0, isRegionChanged: true),
            (zoomLevel: 13.9, distance: 950.0, isRegionChanged: false),
            (zoomLevel: 12.0, distance: 1_050.0, isRegionChanged: true)
        ]
    )
    func didTapExploreHereButton_comparesWithPreviousReExploreByZoomLevel(
        zoomLevel: Double,
        distance: CLLocationDistance,
        isRegionChanged: Bool
    ) async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let store = makeExplorableStore(events: events)
        store.send(.cameraMotionEnded(bounds(centeredAt: userCoordinate), zoomLevel: zoomLevel))
        await store.send(.didTapExploreHereButton).finish()

        store.send(.cameraMotionEnded(bounds(centeredAt: coordinate(movedNorthFrom: userCoordinate, by: distance)), zoomLevel: zoomLevel))
        await store.send(.didTapExploreHereButton).finish()

        #expect(regionChangedValues(in: events) == [false, isRegionChanged])
    }

    @Test("다른 탭에 다녀와 첫 지도 화면을 다시 탐색해도 재탐색 기준점은 직전 재탐색 위치로 남는다")
    func didEnterTab_thenInitialExploration_keepsPreviousReExploreLocation() async {
        let store = makeExplorableStore()
        let defaultCoordinate = PhotoBoothSearchFeature.Constants.defaultDistanceOrigin
        let reExploredBounds = bounds(centeredAt: coordinate(movedNorthFrom: defaultCoordinate, by: 2_000))
        store.send(.updateLocationAuthorization(.denied))
        store.send(.cameraMotionEnded(reExploredBounds, zoomLevel: 14))
        await store.send(.didTapExploreHereButton).finish()

        store.send(.didEnterTab)
        store.send(.onAppear)
        store.send(.updateLocationAuthorization(.denied))
        store.send(.cameraMotionEnded(bounds(centeredAt: defaultCoordinate), zoomLevel: 14))

        #expect(store.initialExplorationState == .completed)
        #expect(store.lastReExploredLocation?.coordinate.latitude == reExploredBounds.center.latitude)
        #expect(store.lastReExploredLocation?.coordinate.longitude == reExploredBounds.center.longitude)
    }

    @Test("길찾기 시트에서 지도 앱을 고르면 바로 길찾기 클릭을 보내고 그 앱의 길찾기 링크를 연다")
    func didSelectDirectionApp_logsRouteClickAndOpensLink() async {
        let events = LockIsolated<[MapAnalyticsEvent]>([])
        let openedURLs = LockIsolated<[URL]>([])
        let store = makeStore(events: events) {
            $0.openURL = OpenURLEffect { url in
                openedURLs.withValue { $0.append(url) }
                return true
            }
        }
        await store.send(.didTapBooth(searchedPhotoBooth)).finish()
        store.send(.didTapDirectionAppsButton)
        events.setValue([])

        await store.send(.didSelectDirectionApp(.naverMap)).finish()

        #expect(events.value == [.mapRouteClick(mapType: .naverMap)])
        #expect(openedURLs.value.count == 1)
        #expect(store.directionSheetPhotoBooth == nil)
    }
}


// MARK: - Helpers

private extension MapFeatureTests {
    /// 저장한 포토부스 탭에서 포토이즘만 고르고 즐겨찾기 마커 필터를 켜 둔 지도 스토어입니다.
    ///
    /// `MapFeature.State`가 `Equatable`이 아니어서 `TestStore` 대신 `Store`로 액션을 보냅니다.
    /// 리듀서가 곧바로 바꾸는 상태만 확인하므로 이펙트가 뒤이어 보내는 액션은 기다리지 않습니다.
    /// 후보를 고른 뒤의 조회와 영역 조회는 응답을 붙잡아 두므로, 조회 결과는 테스트가 직접 보냅니다.
    /// 보낸 분석 이벤트는 `events`에 차례로 모읍니다. 지점 상세를 새로 열었다고 알린 횟수는 `openedPhotoBoothDetails`에 셉니다.
    func makeStore(
        events: LockIsolated<[MapAnalyticsEvent]> = .init([]),
        openedPhotoBoothDetails: LockIsolated<Int> = .init(0),
        dependencies updateDependencies: @escaping (inout DependencyValues) -> Void = { _ in }
    ) -> StoreOf<MapFeature> {
        var state = MapFeature.State()
        state.photoBoothListState.selectedTab = .favorite
        state.photoBoothListState.filteredBrands = [photoism]
        state.isFavoriteMarkerFilterEnabled = true

        return Store(initialState: state) {
            MapFeature()
            Reduce { _, action in
                if case .delegate(.didOpenPhotoBoothDetail) = action {
                    openedPhotoBoothDetails.withValue { $0 += 1 }
                }
                return .none
            }
        } withDependencies: {
            $0.analyticsClient.logEvent = { event in
                guard let event = event as? MapAnalyticsEvent else { return }
                events.withValue { $0.append(event) }
            }
            // 검색 화면을 다시 열면 지도에 반영 중인 검색어로 후보를 다시 요청하므로 빈 페이지로 응답합니다.
            $0.photoBoothClient.searchCandidates = { _, type, _, _ in
                PhotoBoothSearchCandidatePage(type: type, candidates: [], hasNext: false)
            }
            $0.photoBoothClient.fetchSearchPhotoBooths = { _, _ in
                try await Task.sleep(for: .seconds(60))
                return []
            }
            $0.photoBoothClient.fetchSearchBrandFilters = { _ in
                try await Task.sleep(for: .seconds(60))
                return []
            }
            $0.photoBoothClient.fetchPhotoBooths = { _, _ in AsyncThrowingStream { _ in } }
            // 위치 권한을 받으면 위치 추적을 시작하므로 위치를 보내지 않는 스트림으로 둡니다. 위치는 테스트에서 직접 보냅니다.
            $0.mapClient.trackingLocation = { .finished }
            updateDependencies(&$0)
        }
    }

    /// 지도가 보일 때 하는 브랜드·즐겨찾기 조회와 권한 구독을 바로 끝내는 지도 스토어입니다.
    func makeAppearableStore(
        events: LockIsolated<[MapAnalyticsEvent]> = .init([]),
        dependencies updateDependencies: @escaping (inout DependencyValues) -> Void = { _ in }
    ) -> StoreOf<MapFeature> {
        makeStore(events: events) {
            $0.photoBoothClient.loadBrands = { [] }
            $0.photoBoothClient.fetchFavoritePhotoBooths = { [] }
            $0.mapClient.locationAuthorizationStatus = { .finished }
            $0.mapClient.checkSDKAuthorizationStatus = { .finished }
            updateDependencies(&$0)
        }
    }

    /// 지도가 보일 때의 조회에 더해 영역 조회도 바로 끝내는 지도 스토어입니다. 재탐색한 뒤 이펙트가 끝나기를 기다릴 수 있습니다.
    func makeExplorableStore(events: LockIsolated<[MapAnalyticsEvent]> = .init([])) -> StoreOf<MapFeature> {
        makeAppearableStore(events: events) {
            $0.photoBoothClient.fetchPhotoBooths = { _, _ in AsyncThrowingStream { $0.finish() } }
        }
    }

    /// 주어진 좌표에서 북쪽으로 `distance`m쯤 옮긴 좌표입니다.
    ///
    /// 위도 1도를 111km로 어림하므로, 기준 거리와 견줄 때는 기준 거리에서 50m 넘게 떨어진 값을 씁니다.
    func coordinate(movedNorthFrom coordinate: GeographicCoordinate, by distance: CLLocationDistance) -> GeographicCoordinate {
        GeographicCoordinate(latitude: coordinate.latitude + distance / 111_000, longitude: coordinate.longitude)
    }

    /// 보낸 재탐색 이벤트의 지역 변경 여부를 차례로 모읍니다.
    func regionChangedValues(in events: LockIsolated<[MapAnalyticsEvent]>) -> [Bool] {
        events.value.compactMap { event in
            guard case let .mapReExplore(_, regionChanged) = event else { return nil }
            return regionChanged
        }
    }

    /// 가운데가 주어진 좌표인 지도 범위입니다. 첫 지도 화면 탐색은 카메라가 목표 근처에 있어야 조회하므로 목표를 가운데에 둡니다.
    func bounds(centeredAt coordinate: GeographicCoordinate) -> GeographicBoundingBox {
        GeographicBoundingBox(
            minLatitude: coordinate.latitude - 0.005,
            minLongitude: coordinate.longitude - 0.005,
            maxLatitude: coordinate.latitude + 0.005,
            maxLongitude: coordinate.longitude + 0.005
        )
    }

    /// 검색 화면에서 후보를 고릅니다. 지도는 이때부터 그 후보의 부스 목록을 조회합니다.
    ///
    /// 기준 좌표와 거리 표기 여부를 주지 않으면 위치를 모른 채 검색한 것처럼 기본 좌표로 넘기고 거리를 표기하지 않습니다.
    @discardableResult
    func selectCandidate(
        _ candidate: PhotoBoothSearchCandidate,
        distanceOrigin: GeographicCoordinate = PhotoBoothSearchFeature.Constants.defaultDistanceOrigin,
        isDistanceVisible: Bool = false,
        in store: StoreOf<MapFeature>
    ) -> StoreTask {
        store.send(.photoBoothSearchAction(.delegate(.didSelectCandidate(
            candidate: candidate,
            distanceOrigin: distanceOrigin,
            isDistanceVisible: isDistanceVisible
        ))))
    }

    /// 후보를 고르고, 지도가 조회한 결과가 도착한 상태로 만듭니다.
    func selectSearchResult(
        _ candidate: PhotoBoothSearchCandidate,
        result: PhotoBoothSearchResult,
        in store: StoreOf<MapFeature>
    ) {
        selectCandidate(candidate, in: store)
        store.send(.searchResultResponse(.success(result), candidate: candidate, generation: store.searchResultFetchGeneration))
    }

    var userLocation: CLLocation {
        CLLocation(latitude: 37.4979, longitude: 127.0276)
    }

    var userCoordinate: GeographicCoordinate {
        GeographicCoordinate(latitude: userLocation.coordinate.latitude, longitude: userLocation.coordinate.longitude)
    }

    var gangnamBounds: GeographicBoundingBox {
        GeographicBoundingBox(minLatitude: 37.49, minLongitude: 127.02, maxLatitude: 37.50, maxLongitude: 127.03)
    }

    var photoism: PhotoBoothBrand {
        PhotoBoothBrand(id: 1, name: "포토이즘", englishName: "PHOTOISM", imageURL: nil)
    }

    var life4cut: PhotoBoothBrand {
        PhotoBoothBrand(id: 2, name: "인생네컷", englishName: "LIFE4CUT", imageURL: nil)
    }

    var searchedPhotoBooth: PhotoBooth {
        makePhotoBooth(id: "1")
    }

    /// 저장한 포토부스입니다. 검색 결과 부스와 같은 자리에 있고, 지도 스토어가 골라 둔 포토이즘이라 검색 전에도 지도에 그려집니다.
    var favoritePhotoBooth: PhotoBooth {
        PhotoBooth(
            id: "7",
            brand: photoism,
            name: "강남7호점",
            coordinate: searchedPhotoBooth.coordinate,
            address: searchedPhotoBooth.address,
            isFavorite: true
        )
    }

    /// 영역 조회로 받은 저장한 포토부스입니다. 조회 때 잰 거리가 있고, 즐겨찾기 응답 전이라 하트는 꺼져 있습니다.
    var regionFavoritePhotoBooth: PhotoBooth {
        PhotoBooth(
            id: favoritePhotoBooth.id,
            brand: favoritePhotoBooth.brand,
            name: favoritePhotoBooth.name,
            coordinate: favoritePhotoBooth.coordinate,
            address: favoritePhotoBooth.address,
            nearbyDistance: GeographicDistance(meters: 120.5)
        )
    }

    /// 저장한 포토부스 하나가 화면 안에 그려진 지도로 만듭니다.
    ///
    /// 위치 권한을 받기 전이라 카메라가 멈춰도 첫 지도 화면을 조회하지 않으므로, 즐겨찾기 응답과 마커 계산만 기다립니다.
    func showFavoritePhotoBooth(in store: StoreOf<MapFeature>) async {
        await store.send(.cameraMotionEnded(bounds(centeredAt: favoritePhotoBooth.coordinate), zoomLevel: 14)).finish()
        await store.send(.favoritePhotoBoothsResponse(
            .success([favoritePhotoBooth]),
            generation: store.favoriteFetchGeneration
        )).finish()
    }

    func makePhotoBooth(id: PhotoBooth.ID) -> PhotoBooth {
        PhotoBooth(
            id: id,
            brand: life4cut,
            name: "강남\(id)호점",
            coordinate: .init(latitude: 37.5021077, longitude: 127.0271830),
            address: "서울 강남구 강남대로102길 16"
        )
    }

    var photoBoothCandidate: PhotoBoothSearchCandidate {
        PhotoBoothSearchCandidate(type: .photoBooth, keyword: "인생네컷 강남1호점", filterGroup: .init())
    }

    var photoBoothResult: PhotoBoothSearchResult {
        PhotoBoothSearchResult(photoBooths: [searchedPhotoBooth], brandFilters: [])
    }

    var regionCandidate: PhotoBoothSearchCandidate {
        PhotoBoothSearchCandidate(type: .region, keyword: "서울특별시 강남구", filterGroup: .init())
    }

    var regionResult: PhotoBoothSearchResult {
        PhotoBoothSearchResult(
            photoBooths: [searchedPhotoBooth],
            brandFilters: [PhotoBoothSearchBrandFilter(brand: life4cut, count: 1)]
        )
    }

    /// 같은 이름의 지점이 여러 곳이라 부스 후보인데도 결과 시트로 보여 주는 조회 결과입니다.
    var multiplePhotoBoothResult: PhotoBoothSearchResult {
        PhotoBoothSearchResult(photoBooths: [makePhotoBooth(id: "1"), makePhotoBooth(id: "2")], brandFilters: [])
    }

    /// 결과 시트로 보여 주는 검색 결과의 후보입니다. 지역 후보 또는 여러 지점으로 나온 부스 후보입니다.
    func searchResultSheetCandidate(isPhotoBoothCandidate: Bool) -> PhotoBoothSearchCandidate {
        isPhotoBoothCandidate ? photoBoothCandidate : regionCandidate
    }

    /// 결과 시트로 보여 주는 검색 결과를 고릅니다. 지역 후보 또는 여러 지점으로 나온 부스 후보입니다.
    func selectSearchResultSheet(in store: StoreOf<MapFeature>, isPhotoBoothCandidate: Bool) {
        let candidate = searchResultSheetCandidate(isPhotoBoothCandidate: isPhotoBoothCandidate)
        let result = isPhotoBoothCandidate ? multiplePhotoBoothResult : regionResult
        selectSearchResult(candidate, result: result, in: store)
    }
}
