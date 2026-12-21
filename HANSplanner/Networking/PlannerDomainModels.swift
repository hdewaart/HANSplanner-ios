import Foundation

struct PlannerProjectDeadline: Decodable, Identifiable {
    let id: Int
    let projectNumber: Int
    let product: String?
    let title: String?
    let dueDate: String
    let deadlineStatus: String
    let daysUntilDue: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case product
        case title
        case dueDate = "due_date"
        case deadlineStatus = "deadline_status"
        case daysUntilDue = "days_until_due"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        let decodedDueDate = try container.decode(String.self, forKey: .dueDate)
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.calendar = Calendar(identifier: .gregorian)
        dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dateFormatter.dateFormat = "yyyy-MM-dd"
        dateFormatter.isLenient = false
        guard let parsedDueDate = dateFormatter.date(from: decodedDueDate),
              dateFormatter.string(from: parsedDueDate) == decodedDueDate else {
            throw DecodingError.dataCorruptedError(
                forKey: .dueDate,
                in: container,
                debugDescription: "A project deadline contained an invalid due date."
            )
        }
        dueDate = decodedDueDate
        deadlineStatus = try container.decode(String.self, forKey: .deadlineStatus)
        daysUntilDue = try container.decodeFlexibleIntIfPresent(forKey: .daysUntilDue) ?? 0
        guard id > 0, projectNumber > 0 else {
            throw DecodingError.dataCorruptedError(
                forKey: .id,
                in: container,
                debugDescription: "A project deadline contained an invalid project identifier."
            )
        }
        guard deadlineStatus == "overdue" || deadlineStatus == "due_soon" else {
            throw DecodingError.dataCorruptedError(
                forKey: .deadlineStatus,
                in: container,
                debugDescription: "A project deadline contained an invalid status."
            )
        }
    }
}

struct PlannerProjectDeadlinesPage: Decodable {
    let data: [PlannerProjectDeadline]
    let currentPage: Int
    let lastPage: Int
    let total: Int
    let from: Int
    let to: Int

    private struct Pagination: Decodable {
        let currentPage: Int
        let lastPage: Int
        let total: Int
        let from: Int
        let to: Int

        private enum CodingKeys: String, CodingKey {
            case currentPage = "current_page"
            case lastPage = "last_page"
            case total
            case from
            case to
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            currentPage = max(
                1,
                try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
            )
            lastPage = max(
                1,
                try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
            )
            total = max(0, try container.decodeFlexibleIntIfPresent(forKey: .total) ?? 0)
            from = max(0, try container.decodeFlexibleIntIfPresent(forKey: .from) ?? 0)
            to = max(0, try container.decodeFlexibleIntIfPresent(forKey: .to) ?? 0)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case data
        case pagination
    }

    static let empty = PlannerProjectDeadlinesPage(
        data: [],
        currentPage: 1,
        lastPage: 1,
        total: 0,
        from: 0,
        to: 0
    )

    private init(
        data: [PlannerProjectDeadline],
        currentPage: Int,
        lastPage: Int,
        total: Int,
        from: Int,
        to: Int
    ) {
        self.data = data
        self.currentPage = currentPage
        self.lastPage = lastPage
        self.total = total
        self.from = from
        self.to = to
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pagination = try container.decode(Pagination.self, forKey: .pagination)
        data = try container.decode([PlannerProjectDeadline].self, forKey: .data)
        currentPage = pagination.currentPage
        lastPage = pagination.lastPage
        total = pagination.total
        from = pagination.from
        to = pagination.to
    }
}

struct PlannerProject: Decodable, Identifiable {
    struct Account: Decodable {
        let name: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                name = try container.decodeIfPresent(String.self, forKey: .name)
                return
            }
            if (try? decoder.unkeyedContainer()) != nil {
                name = nil
                return
            }
            throw DecodingError.typeMismatch(
                Account.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected an account object or array."
                )
            )
        }

        init(name: String?) {
            self.name = name
        }
    }

    let id: Int
    let projectNumber: Int
    let created: String?
    let dueDate: String?
    let product: String?
    let title: String?
    let account: Account?
    let status: Int?

    var accountName: String? { account?.name }
    var displayTitle: String { title ?? product ?? "Untitled project" }
    var isConfirmed: Bool { status == 1 }

    enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case created
        case dueDate = "due_date"
        case product
        case title
        case account
        case status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        created = try container.decodeIfPresent(String.self, forKey: .created)
        dueDate = try container.decodeIfPresent(String.self, forKey: .dueDate)
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        account = try container.decodeIfPresent(Account.self, forKey: .account)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
    }

    init(details: PlannerProjectDetails) {
        id = details.id
        projectNumber = details.projectNumber
        created = details.created
        dueDate = details.dueDate
        product = details.product
        title = details.title
        account = details.account.map { Account(name: $0.name) }
        status = details.status
    }
}

struct PlannerBookingChoice: Decodable, Identifiable {
    private struct NamedRelation: Decodable {
        let id: Int?
        let name: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                id = try container.decodeFlexibleIntIfPresent(forKey: .id)
                name = try container.decodeFlexibleStringIfPresent(forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
                id = nil
                name = nil
            } else {
                throw DecodingError.typeMismatch(
                    NamedRelation.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a relation object or array."
                    )
                )
            }
        }
    }

    let id: Int
    let number: Int
    let product: String?
    let title: String?
    let created: String?
    let projectNumber: Int?
    let projectID: Int?
    let facilityID: Int?
    let description: String?
    let advertiser: String?
    let rateID: Int?
    let accountID: Int?
    let agencyID: Int?
    let productionCompanyID: Int?
    let accountName: String?
    let agencyName: String?
    let productionCompanyName: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case number = "book_nr"
        case product
        case title
        case created
        case projectNumber = "project_nr"
        case projectID = "project_id"
        case facilityID = "facility_id"
        case description
        case advertiser
        case rateID = "rate_id"
        case accountID = "account_id"
        case agencyID = "agency_id"
        case productionCompanyID = "production_company_id"
        case account
        case agency
        case productionCompany = "production_company"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        number = try container.decodeFlexibleInt(forKey: .number)
        product = try container.decodeFlexibleStringIfPresent(forKey: .product)
        title = try container.decodeFlexibleStringIfPresent(forKey: .title)
        created = try container.decodeFlexibleStringIfPresent(forKey: .created)
        projectNumber = try container.decodeFlexibleIntIfPresent(forKey: .projectNumber)
        projectID = try container.decodeFlexibleIntIfPresent(forKey: .projectID)
        facilityID = try container.decodeFlexibleIntIfPresent(forKey: .facilityID)
        description = try container.decodeFlexibleStringIfPresent(forKey: .description)
        advertiser = try container.decodeFlexibleStringIfPresent(forKey: .advertiser)
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        let account = try container.decodeIfPresent(NamedRelation.self, forKey: .account)
        let agency = try container.decodeIfPresent(NamedRelation.self, forKey: .agency)
        let productionCompany = try container.decodeIfPresent(
            NamedRelation.self,
            forKey: .productionCompany
        )
        accountID = try container.decodeFlexibleIntIfPresent(forKey: .accountID) ?? account?.id
        agencyID = try container.decodeFlexibleIntIfPresent(forKey: .agencyID) ?? agency?.id
        productionCompanyID = try container.decodeFlexibleIntIfPresent(
            forKey: .productionCompanyID
        ) ?? productionCompany?.id
        accountName = account?.name
        agencyName = agency?.name
        productionCompanyName = productionCompany?.name
    }

    var displayTitle: String {
        [product, title, accountName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Booking #\(number)"
    }
}

struct PlannerBookingChoices: Decodable {
    let data: [PlannerBookingChoice]
    let hasMore: Bool
}

struct PlannerProjectDetails: Decodable, Identifiable {
    struct NamedRelation: Decodable {
        let name: String?

        enum CodingKeys: String, CodingKey {
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                name = try container.decodeIfPresent(String.self, forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
                name = nil
            } else {
                throw DecodingError.typeMismatch(
                    NamedRelation.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a relation object or array."
                    )
                )
            }
        }
    }

    let id: Int
    let projectNumber: Int
    let status: Int?
    let rateID: Int?
    let fixedPrice: String?
    let accountID: Int?
    let agencyID: Int?
    let productionCompanyID: Int?
    let account: NamedRelation?
    let agency: NamedRelation?
    let productionCompany: NamedRelation?
    let product: String?
    let title: String?
    let description: String?
    let advertiser: String?
    let instructions: String?
    let created: String?
    let dueDate: String?
    let createdBy: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case status
        case rateID = "rate_id"
        case fixedPrice = "fixed_price"
        case accountID = "account_id"
        case agencyID = "agency_id"
        case productionCompanyID = "production_company_id"
        case account
        case agency
        case productionCompany = "production_company"
        case product
        case title
        case description
        case advertiser
        case instructions
        case created
        case dueDate = "due_date"
        case createdBy = "created_by"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        fixedPrice = try container.decodeFlexibleStringIfPresent(forKey: .fixedPrice)
        accountID = try container.decodeFlexibleIntIfPresent(forKey: .accountID)
        agencyID = try container.decodeFlexibleIntIfPresent(forKey: .agencyID)
        productionCompanyID = try container.decodeFlexibleIntIfPresent(
            forKey: .productionCompanyID
        )
        account = try container.decodeIfPresent(NamedRelation.self, forKey: .account)
        agency = try container.decodeIfPresent(NamedRelation.self, forKey: .agency)
        productionCompany = try container.decodeIfPresent(
            NamedRelation.self,
            forKey: .productionCompany
        )
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        advertiser = try container.decodeIfPresent(String.self, forKey: .advertiser)
        instructions = try container.decodeIfPresent(String.self, forKey: .instructions)
        created = try container.decodeFlexibleStringIfPresent(forKey: .created)
        dueDate = try container.decodeFlexibleStringIfPresent(forKey: .dueDate)
        createdBy = try container.decodeIfPresent(String.self, forKey: .createdBy)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
    }
}

struct PlannerRate: Decodable, Identifiable {
    let id: Int
    let name: String
    let isDefault: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case isDefault = "selected"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        isDefault = try container.decodeFlexibleBoolIfPresent(forKey: .isDefault) ?? false
    }
}

struct PlannerFacility: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String

    private enum CodingKeys: String, CodingKey {
        case id
        case name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decode(String.self, forKey: .name)
    }
}

struct PlannerClientPage: Decodable {
    let data: [PlannerClient]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerClient].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerClient: Decodable, Identifiable {
    let id: Int
    let name: String
    let nameIsFallback: Bool
    let relationNumber: Int?
    let address: String?
    let postalCode: String?
    let city: String?
    let countryCode: String?
    let phone: String?
    let email: String?
    let status: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case relationNumber = "relation_nr"
        case address
        case postalCode = "pcode"
        case city
        case countryCode = "country_code"
        case phone = "phone_nr1"
        case email
        case status = "enabled"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name)
        name = decodedName ?? "Client \(id)"
        nameIsFallback = decodedName == nil
        relationNumber = try container.decodeFlexibleIntIfPresent(forKey: .relationNumber)
        address = try container.decodeIfPresent(String.self, forKey: .address)
        postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
        city = try container.decodeIfPresent(String.self, forKey: .city)
        countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
    }
}

struct PlannerContactSummary: Decodable, Identifiable {
    struct Relation: Decodable {
        let name: String?
    }

    let id: Int
    let name: String
    let nameIsFallback: Bool
    let function: String?
    let firstName: String?
    let lastName: String?
    let email: String?
    let phone: String?
    let fax: String?
    let mobile: String?
    let privatePhone: String?
    let remarks: String?
    let relationID: Int?
    let status: Int?
    let updatedAt: String?
    let clientName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name = "display_name"
        case firstName = "first_name"
        case lastName = "last_name"
        case function
        case email
        case phone = "phone_nr"
        case fax = "fax_nr"
        case mobile = "mobile_nr"
        case privatePhone = "private_nr"
        case remarks
        case relationID = "relation_id"
        case status = "enabled"
        case updatedAt = "updated_at"
        case relation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name)
        name = decodedName ?? "Contact \(id)"
        nameIsFallback = decodedName == nil
        firstName = try container.decodeIfPresent(String.self, forKey: .firstName)
        lastName = try container.decodeIfPresent(String.self, forKey: .lastName)
        function = try container.decodeIfPresent(String.self, forKey: .function)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        fax = try container.decodeIfPresent(String.self, forKey: .fax)
        mobile = try container.decodeIfPresent(String.self, forKey: .mobile)
        privatePhone = try container.decodeIfPresent(String.self, forKey: .privatePhone)
        remarks = try container.decodeIfPresent(String.self, forKey: .remarks)
        relationID = try container.decodeFlexibleIntIfPresent(forKey: .relationID)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        clientName = try container.decodeIfPresent(Relation.self, forKey: .relation)?.name
    }
}

struct PlannerCountry: Decodable, Identifiable {
    let code: String
    let name: String
    let currencyCode: String?
    let currencySymbol: String?

    var id: String { code }

    enum CodingKeys: String, CodingKey {
        case code
        case name
        case currencyCode = "currency_code"
        case currencySymbol = "symbol"
    }
}

struct PlannerContactPage: Decodable {
    let data: [PlannerContactSummary]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerContactSummary].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerClientDetails: Decodable, Identifiable {
    let id: Int
    let name: String
    let nameIsFallback: Bool
    let relationNumber: Int?
    let address: String?
    let addressExt: String?
    let postalCode: String?
    let city: String?
    let countryCode: String?
    let phone: String?
    let secondPhone: String?
    let email: String?
    let website: String?
    let remarks: String?
    let invoiceAttention: String?
    let iban: String?
    let taxNumber: String?
    let invoiceEmail: String?
    let postAddress: String?
    let postPostalCode: String?
    let postCity: String?
    let postCountryCode: String?
    let alternateCountryCode: String?
    let alternateCurrencyCode: String?
    let rateID: Int?
    let internalAccount: Bool
    let enabled: Int?
    let updatedAt: String?
    let contacts: [PlannerContactSummary]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case relationNumber = "relation_nr"
        case address
        case addressExt = "address_ext"
        case postalCode = "pcode"
        case city
        case countryCode = "country_code"
        case phone = "phone_nr1"
        case secondPhone = "phone_nr2"
        case email
        case website = "url"
        case remarks
        case invoiceAttention = "invoice_attention"
        case iban
        case taxNumber = "tax_nr"
        case invoiceEmail = "invoice_email"
        case postAddress = "post_address"
        case postPostalCode = "post_pcode"
        case postCity = "post_city"
        case postCountryCode = "post_country_code"
        case alternateCountryCode = "alternate_country_code"
        case alternateCurrencyCode = "alternate_currency_code"
        case rateID = "rate_id"
        case internalAccount = "internal_account"
        case enabled
        case updatedAt = "updated_at"
        case contacts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name)
        name = decodedName ?? "Client \(id)"
        nameIsFallback = decodedName == nil
        relationNumber = try container.decodeFlexibleIntIfPresent(forKey: .relationNumber)
        address = try container.decodeIfPresent(String.self, forKey: .address)
        addressExt = try container.decodeIfPresent(String.self, forKey: .addressExt)
        postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
        city = try container.decodeIfPresent(String.self, forKey: .city)
        countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        secondPhone = try container.decodeIfPresent(String.self, forKey: .secondPhone)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        website = try container.decodeIfPresent(String.self, forKey: .website)
        remarks = try container.decodeIfPresent(String.self, forKey: .remarks)
        invoiceAttention = try container.decodeIfPresent(String.self, forKey: .invoiceAttention)
        iban = try container.decodeIfPresent(String.self, forKey: .iban)
        taxNumber = try container.decodeIfPresent(String.self, forKey: .taxNumber)
        invoiceEmail = try container.decodeIfPresent(String.self, forKey: .invoiceEmail)
        postAddress = try container.decodeIfPresent(String.self, forKey: .postAddress)
        postPostalCode = try container.decodeIfPresent(String.self, forKey: .postPostalCode)
        postCity = try container.decodeIfPresent(String.self, forKey: .postCity)
        postCountryCode = try container.decodeIfPresent(String.self, forKey: .postCountryCode)
        alternateCountryCode = try container.decodeIfPresent(
            String.self,
            forKey: .alternateCountryCode
        )
        alternateCurrencyCode = try container.decodeIfPresent(
            String.self,
            forKey: .alternateCurrencyCode
        )
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        internalAccount = try container.decodeFlexibleBoolIfPresent(forKey: .internalAccount) ?? false
        enabled = try container.decodeFlexibleIntIfPresent(forKey: .enabled)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        contacts = try container.decodeIfPresent([PlannerContactSummary].self, forKey: .contacts) ?? []
    }
}

