import CoreGraphics
import Foundation

// The scene renders once, clean. Gesture feedback is a separate screen-space
// pass so each circle remains crisp and disappears fully on lift.
let track = try! JSONDecoder().decode([[Double]].self,from:Data(contentsOf:src.appendingPathComponent("track.json")))
private func smooth(_ t:Double,_ start:Double,_ end:Double)->Double {
    let x = min(1,max(0,(t-start)/(end-start)))
    return x*x*(3-2*x)
}
private struct Press {
    var start:Double, end:Double, dx:Double, dy:Double
    var solo:Bool = false
    func point(_ t:Double)->CGPoint {
        let a=track[Int(t)]
        let ease = smooth(t,start,start+14)
        let x:Double
        let y:Double
        if solo {
            // Finger slips right once the plinth comes up against resistance.
            x = dx + 79*smooth(t,19,50) + 94*smooth(t,48,62)
            y = dy + 14*smooth(t,25,49) - 25*smooth(t,49,62)
        } else {
            x = dx + 39*smooth(t,111,149) + 14*smooth(t,149,207) - 6*smooth(t,229,249)
            y = dy * (1 - 0.047*smooth(t,118,162)) - 4*ease + 5*sin(smooth(t,128,225)*Double.pi)
        }
        return CGPoint(x:a[0]+x,y:1080-a[1]-y)
    }
}
private let contacts = [
    Press(start:12,end:55,dx:-81,dy:-39,solo:true),
    Press(start:88,end:266,dx:-94,dy:-109),
    Press(start:98,end:271,dx:-65,dy:5),
    Press(start:107,end:263,dx:-103,dy:133)
]
private func oval(_ pt:CGPoint,_ radius:Double)->CGRect {
    CGRect(x:pt.x-radius,y:pt.y-radius,width:radius*2,height:radius*2)
}
private func color(_ value:CGFloat,_ alpha:CGFloat)->CGColor {CGColor(gray:value,alpha:alpha)}
func drawTouches(_ c:CGContext,_ index:Int) {
    let t=Double(index)
    for finger in contacts {
        let age=t-finger.start
        guard age>=0 && t<finger.end+7 else{continue}
        let press=smooth(age,0,5)
        let strength=press*(1-smooth(t,finger.end,finger.end+7))
        let p=finger.point(t)
        let swell=sin(Double.pi*smooth(age,0,15))
        let radius=(31+4*swell+2.1*smooth(t,118,140))*(0.62+0.38*strength)
        c.saveGState()
        c.setAlpha(strength)
        c.setAllowsAntialiasing(true)
        // One expanding echo at touchdown with no persistent extra controls.
        if age<23 {
            let v=1-pow(1-age/23,2)
            let r=31+42*v
            c.setLineWidth(2.5)
            c.setStrokeColor(color(1,0.71*(1-v)))
            c.strokeEllipse(in:oval(p,r))
        }
        // Short translucent drag trace fades out when the fingers are still.
        c.setLineCap(.round)
        for k in (1...9).reversed(){
            let a=finger.point(max(t-Double(k),finger.start))
            let b=finger.point(max(t-Double(k)+1,finger.start))
            if hypot(b.x-a.x,b.y-a.y)>1 {
                c.setLineWidth(2.3+Double(10-k)*1.2)
                c.setStrokeColor(color(1,Double(10-k)*0.029))
                c.move(to:a);c.addLine(to:b);c.strokePath()
            }
        }
        let shape=oval(p,radius)
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-3),blur:12,color:color(0,0.40))
        c.setFillColor(color(1,0.47))
        c.setStrokeColor(color(1,0.97))
        c.setLineWidth(3.8)
        c.addEllipse(in:shape)
        c.drawPath(using:.fillStroke)
        c.restoreGState()
        c.setLineWidth(1)
        c.setStrokeColor(color(0,0.16))
        c.strokeEllipse(in:oval(p,radius+2.3))
        c.restoreGState()
    }
}
