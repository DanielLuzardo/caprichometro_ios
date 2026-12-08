import Foundation
import XCTest
@testable import Caprichometro

final class NearbyCellGridParityTests: XCTestCase {
    func testCellIDUsesSharedFiveHundredthsDegreeGrid() throws {
        let location = try ApproximateLocation(latitude: 28.12, longitude: -15.43)
        XCTAssertEqual(NearbyCellGrid.cellID(for: location), "v1_2362_3291")
    }

    func testCellIDKeepsPolesAndAntimeridianInsideValidIndices() throws {
        let northPole = try ApproximateLocation(latitude: 90, longitude: 180)
        let southPole = try ApproximateLocation(latitude: -90, longitude: -180)
        XCTAssertEqual(NearbyCellGrid.cellID(for: northPole), "v1_3599_0")
        XCTAssertEqual(NearbyCellGrid.cellID(for: southPole), "v1_0_0")
    }

    func testCellCenterDecodesToExpectedCoordinates() throws {
        let center = try XCTUnwrap(NearbyCellGrid.centerLocation(for: "v1_2362_3291"))
        XCTAssertEqual(center.latitude, 28.125, accuracy: 0.000_001)
        XCTAssertEqual(center.longitude, -15.425, accuracy: 0.000_001)
    }

    func testCellCenterRejectsMalformedAndOutOfRangeIDs() {
        for value in ["", "v2_2362_3291", "v1_-1_0", "v1_3600_0", "v1_0_7200", "v1_1"] {
            XCTAssertNil(NearbyCellGrid.centerLocation(for: value), value)
        }
    }

    func testDistanceUsesCellCenterAndCanRepresentMoreThanFiftyKilometers() throws {
        let origin = try ApproximateLocation(latitude: 28.12, longitude: -15.43)
        let sameCell = NearbyCellGrid.cellID(for: origin)
        let nearDistance = try XCTUnwrap(NearbyCellGrid.distanceInMeters(from: origin, toCellID: sameCell))
        let farCell = NearbyCellGrid.cellID(for: try ApproximateLocation(latitude: 29, longitude: -15.43))
        let farDistance = try XCTUnwrap(NearbyCellGrid.distanceInMeters(from: origin, toCellID: farCell))

        XCTAssertLessThan(nearDistance, 5_000)
        XCTAssertGreaterThan(farDistance, 50_000)
    }

    func testDistanceForMalformedCellIsNil() throws {
        let origin = try ApproximateLocation(latitude: 0, longitude: 0)
        XCTAssertNil(NearbyCellGrid.distanceInMeters(from: origin, toCellID: "invalid"))
    }

    func testApproximateDistanceLabelUsesLocalZoneAndFiveKilometerSteps() {
        XCTAssertEqual(NearbyCellGrid.approximateDistanceLabel(2_499), "En tu zona")
        XCTAssertEqual(NearbyCellGrid.approximateDistanceLabel(2_500), "Aprox. 5 km")
        XCTAssertEqual(NearbyCellGrid.approximateDistanceLabel(12_500), "Aprox. 15 km")
    }

    func testApproximateLocationRejectsNonFiniteAndOutOfRangeCoordinates() {
        XCTAssertThrowsError(try ApproximateLocation(latitude: .infinity, longitude: 0))
        XCTAssertThrowsError(try ApproximateLocation(latitude: 91, longitude: 0))
        XCTAssertThrowsError(try ApproximateLocation(latitude: 0, longitude: -181))
    }
}
