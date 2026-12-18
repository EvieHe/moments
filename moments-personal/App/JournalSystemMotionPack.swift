import Foundation

/// Each PNG is a complete immutable 320px frame, never an APNG delta.
struct JournalSystemMotionPack {
    static let frameCount=60
    static let posterIndex=36
    static let fps=20
    static let headerSize=4+4*frameCount
    private let bytes:Data
    private let frames:[Range<Int>]
    init?(_ input:Data) {
        guard input.count>=Self.headerSize,input.count<=8_000_000,input.prefix(4)==Data("MSP1".utf8) else{return nil}
        let data=Data(input)
        var ranges:[Range<Int>]=[],offset=Self.headerSize
        let signature:[UInt8]=[137,80,78,71,13,10,26,10]
        for i in 0..<Self.frameCount {
            let start=4+i*4,n=data[start..<start+4].reduce(0){($0<<8)|Int($1)}
            guard n>=24,n<=512_000,n<=data.count-offset,data[offset..<offset+8].elementsEqual(signature) else{return nil}
            ranges.append(offset..<offset+n);offset+=n
        }
        guard offset==data.count else{return nil}
        bytes=data;frames=ranges
    }
    func png(_ index:Int)->Data? {
        guard frames.indices.contains(index) else{return nil}
        return bytes.subdata(in:frames[index])
    }
    static func index(phase:Double)->Int {
        guard phase.isFinite else{return posterIndex}
        return min(frameCount-1,max(0,Int((min(1,max(0,phase))*Double(frameCount)+1e-8).rounded(.down))))
    }
    static func sampleRate(activeCount:Int)->Int {min(fps,max(1,32/max(1,activeCount)))}
}
