// From the repository root:
// swiftc -O native/Water.swift native/Runoff.swift native/tests/RunoffCheck.swift -o /tmp/runoff-check && /tmp/runoff-check
import Foundation

@main struct RunoffCheck {
    static func main() {
        for button in [false,true] {
            for hz in [30,60,120] {
                let sim=Shower(button:button)
                var released=0
                for frame in 0..<30*hz {
                    let t=Double(frame)/Double(hz)
                    sim.advance(t,t.truncatingRemainder(dividingBy:1.6))
                    let rim=sim.runoff
                    precondition(rim.pools.count<35 && sim.drops.count<400)
                    precondition(rim.pools.allSatisfy { $0.x.isFinite && $0.radius.isFinite && $0.volume>=0 })
                    released+=rim.falling.filter { $0.age==0 }.count
                }
                print("button",button,hz,"fps, released",released)
                precondition(released>0)
            }
        }

        // The optical trail must stay continuous as a bead accelerates, with
        // no smear before release or gaps between successive exposures.
        for hz in [60,120] {
            let fps=Double(hz)
            var drop=Runoff.Free(x:100,y:85,r:3.2,vx:0)
            precondition(drop.exposure(fps:fps)==0)
            for frame in 1...(hz*2/3) {
                let y=drop.height,spread=drop.exposure(fps:fps)
                drop.age=Double(frame)/fps
                let next=drop.exposure(fps:fps)
                precondition(next>=spread && next<=drop.velocity/fps)
                precondition(drop.height-y <= 2*drop.r+0.5*(spread+next))
            }
        }
        // A newborn lens overlapping a mature one must not make it blink out.
        let sim=Shower()
        sim.drops=[Bead(x:50,y:40,r:2.7,age:1),Bead(x:51,y:40,r:2.1)]
        sim.advance(0,30)
        for i in 1...10 {
            sim.advance(Double(i)/120,30)
            precondition(sim.drops.contains {abs($0.x-50)<2 && $0.radius>=2.65})
        }
        // The first bead stays attached and moves along the curved edge.
        // A second input at its current position pushes it over the threshold.
        var rim=Runoff(button:true)
        rim.collect(15,18)
        for _ in 0..<30 { rim.advance(1.0/60) }
        precondition(rim.pools[0].x>15 && rim.falling.isEmpty)
        rim.collect(rim.pools[0].x,48)
        var neck=false
        for _ in 0..<50 {
            rim.advance(1.0/60)
            neck=neck || (rim.pools.first?.neck ?? 0)>0
        }
        precondition(neck && !rim.pools.isEmpty && rim.falling.count==1 && rim.falling[0].height>90)
    }
}
