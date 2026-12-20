import SwiftUI
import UIKit

struct PinceflixBrandView: View {
    var height: CGFloat = 28

    private var clawImage: UIImage? {
        if let url = Bundle.main.url(forResource: "pince-claw", withExtension: "png") {
            return UIImage(contentsOfFile: url.path)
        }
        return nil
    }

    var body: some View {
        HStack(alignment: .center, spacing: 1) {
            if let uiImg = clawImage {
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFit()
                    .frame(height: height * 1.15)
            } else {
                Text("P")
                    .font(.system(size: height, weight: .black))
                    .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
            }
            Text("INCEFLIX")
                .font(.system(size: height * 0.92, weight: .black))
                .tracking(1.5)
                .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("PINCEFLIX")
    }
}
