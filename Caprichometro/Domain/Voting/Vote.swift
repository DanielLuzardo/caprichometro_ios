struct Vote: Equatable, Sendable {
    let capriceID: String
    let voterID: String
    let option: Int
    let timestamp: Int64
}
