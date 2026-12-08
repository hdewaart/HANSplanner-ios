import SwiftUI

struct PlannerCompanyLogo: View {
    let company: PlannerCompany?

    @ViewBuilder
    var body: some View {
        if let company, let filename = company.imageFilename, !filename.isEmpty {
            AsyncImage(url: PlannerAPI.companyImageURL(filename: filename)) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                Color.clear
            }
            .frame(width: 24, height: 24)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .accessibilityLabel("\(company.name) logo")
        }
    }
}
