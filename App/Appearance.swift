import SwiftUI

struct Surface: ViewModifier {
    private let shape = RoundedRectangle(cornerRadius:13, style:.continuous)
    func body(content: Content) -> some View {
        content.background {
            shape.fill(LinearGradient(colors:[Color(white:0.135),Color(white:0.098)], startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(shape.stroke(LinearGradient(colors:[Color.white.opacity(0.13),Color.white.opacity(0.025)],startPoint:.top,endPoint:.bottom),lineWidth:1))
                .shadow(color:.black.opacity(0.35),radius:1.5,x:1,y:2)
                .shadow(color:.black.opacity(0.25),radius:6,x:3,y:7)
        }
    }
}

struct Intro: View {
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing:22) {
            HStack(spacing:6) {
                ForEach(0..<13,id:\.self) { index in
                    let heights: [CGFloat] = [8,16,11,35,26,59,85,48,27,42,19,10,6]
                    Capsule().fill(index == 6 ? Color.white : Color(red:0.54,green:0.97,blue:0.81))
                        .frame(width:5,height:landed ? heights[index] : 5)
                        .offset(y:landed ? 0 : -42)
                        .opacity(landed ? 1 : 0)
                        .animation(.interpolatingSpring(stiffness:240,damping:14).delay(Double(index)*0.028),value:landed)
                }
            }.frame(height:98).shadow(color:.mint.opacity(0.25),radius:16)
            Text("OffComms").font(.system(size:28,weight:.semibold,design:.rounded)).tracking(-0.6)
                .opacity(landed ? 1 : 0).offset(y:landed ? 0 : 6).animation(.easeOut(duration:0.35).delay(0.16),value:landed)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background {
                ZStack {
                    Color(white:0.045)
                    RadialGradient(colors:[Color.mint.opacity(0.10),.clear],center:.center,startRadius:1,endRadius:250)
                    Canvas { context,size in
                        for i in 0..<68 {
                            let x = (Double(i)*0.618033).truncatingRemainder(dividingBy:1) * size.width
                            let y = (Double(i*i)*0.37127).truncatingRemainder(dividingBy:1) * size.height
                            let d: CGFloat = i % 3 == 0 ? 2 : 1
                            context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:d,height:d)),with:.color(.white.opacity(0.24)))
                        }
                    }
                }
            }.onAppear { landed = !reduceMotion }
    }
}
