import XCTest
@testable import HANSplanner

private struct TestClientDetailsEnvelope: Decodable {
    let data: PlannerClientDetails
}

final class PlannerProjectTests: XCTestCase {
    func testDecodesCompanyLogoFilename() throws {
        let json = """
        {
          "id": 7,
          "name": "Example company",
          "short_name": "Example",
          "company_image_filename": "company-logo.png"
        }
        """.data(using: .utf8)!

        let company = try JSONDecoder().decode(PlannerCompany.self, from: json)

        XCTAssertEqual(company.imageFilename, "company-logo.png")
        XCTAssertEqual(
            PlannerAPI.companyImageURL(filename: "company-logo.png").absoluteString,
            "https://dev.hansplanner.com/images/company/company-logo.png"
        )
    }

    func testDecodesProjectListUsingLaravelFieldNames() throws {
        let json = """
        {
          "data": [
            {
              "id": 42,
              "project_nr": "2026007",
              "created": "2026-12-01",
              "due_date": "2026-12-31",
              "product": "Studio booking",
              "title": "Winter campaign",
              "account": { "name": "Example client" },
              "status": 1
            }
          ],
          "current_page": 1,
          "last_page": 3
        }
        """.data(using: .utf8)!

        let page = try JSONDecoder().decode(PlannerProjectPage.self, from: json)

        XCTAssertEqual(page.currentPage, 1)
        XCTAssertEqual(page.lastPage, 3)
        XCTAssertEqual(page.data.count, 1)
        XCTAssertEqual(page.data[0].id, 42)
        XCTAssertEqual(page.data[0].projectNumber, 2026007)
        XCTAssertEqual(page.data[0].displayTitle, "Winter campaign")
        XCTAssertEqual(page.data[0].accountName, "Example client")
        XCTAssertTrue(page.data[0].isConfirmed)
    }

    func testFormatsProjectDatesInLocaleWithoutTime() {
        let locale = Locale(identifier: "en_GB")

        XCTAssertEqual(
            PlannerDateFormatting.displayDate("2026-12-01T00:00:00.000000Z", locale: locale),
            "01/12/2026"
        )
        XCTAssertEqual(
            PlannerDateFormatting.displayDate("2026-12-01", locale: locale),
            "01/12/2026"
        )
    }

    func testDecodesCalendarEventsFromSupportedLaravelEnvelopes() throws {
        let event = """
        {
          "id": "91",
          "title": "Studio booking",
          "book_nr": 1204,
          "project_nr": "2026007",
          "start": "2026-12-01T10:00:00.000Z",
          "end": "2026-12-01T12:30:00Z",
          "resource_id": "16",
          "resources": "16,17",
          "booked_operator_id": "17",
          "resource": { "id": 16, "name": "Studio A", "category": "0" },
          "account": { "name": "Example client" },
          "type": "1",
          "completed": "0",
          "maintenance": 1,
          "leadtime": "01:15",
          "bumpertime": "00:10",
          "cleanuptime": "20",
          "updated_at": "2026-11-30T12:00:00.000000Z"
        }
        """

        let payloads = [
            "[\(event)]",
            "{\"data\":[\(event)]}",
            "{\"events\":[\(event)]}",
            "{\"data\":{\"data\":[\(event)]}}"
        ]

        for payload in payloads {
            let data = try XCTUnwrap(payload.data(using: .utf8))
            let response = try JSONDecoder().decode(PlannerCalendarEventsEnvelope.self, from: data)
            let decodedEvent = try XCTUnwrap(response.events.first)

            XCTAssertEqual(decodedEvent.id, 91)
            XCTAssertEqual(decodedEvent.displayTitle, "Studio booking")
            XCTAssertEqual(decodedEvent.bookingNumber, "1204")
            XCTAssertEqual(decodedEvent.projectNumber, "2026007")
            XCTAssertEqual(decodedEvent.resourceID, 16)
            XCTAssertEqual(decodedEvent.assignedResourceIDs, Set([16, 17]))
            XCTAssertEqual(decodedEvent.bookedOperatorID, 17)
            XCTAssertEqual(decodedEvent.resourceName, "Studio A")
            XCTAssertEqual(decodedEvent.resourceCategory, 0)
            XCTAssertEqual(decodedEvent.accountName, "Example client")
            XCTAssertEqual(decodedEvent.eventType, 1)
            XCTAssertFalse(decodedEvent.completed)
            XCTAssertTrue(decodedEvent.maintenance)
            XCTAssertEqual(decodedEvent.leadTimeMinutes, 75)
            XCTAssertEqual(decodedEvent.bumperTimeMinutes, 10)
            XCTAssertEqual(decodedEvent.cleanupTimeMinutes, 20)
            XCTAssertEqual(decodedEvent.updatedAt, "2026-11-30T12:00:00.000000Z")
        }
    }

    func testDecodesCalendarResourcesFromLaravelArray() throws {
        let json = """
        [
          {
            "id": "16",
            "name": "Studio A",
            "category": "0",
            "position": 3,
            "group_key": "custom:2:Studios",
            "group_sort_key": "002:custom:2:Studios",
            "group_label": "Studios"
          }
        ]
        """.data(using: .utf8)!

        let resources = try JSONDecoder().decode([PlannerCalendarResource].self, from: json)
        let resource = try XCTUnwrap(resources.first)

        XCTAssertEqual(resource.id, 16)
        XCTAssertEqual(resource.name, "Studio A")
        XCTAssertEqual(resource.category, 0)
        XCTAssertEqual(resource.position, 3)
        XCTAssertEqual(resource.groupKey, "custom:2:Studios")
        XCTAssertEqual(resource.groupSortKey, "002:custom:2:Studios")
        XCTAssertEqual(resource.groupLabel, "Studios")
    }

    func testCalendarEventAppearanceUsesWebStatusPrecedence() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 12)))
        let formatter = ISO8601DateFormatter()
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10)))

        func decodeEvent(_ overrides: [String: Any] = [:]) throws -> PlannerCalendarEvent {
            var payload: [String: Any] = [
                "id": 31,
                "start": formatter.string(from: start),
                "end": formatter.string(from: start.addingTimeInterval(3_600)),
                "type": 1,
                "created": "2026-12-07",
                "enabled": 1
            ]
            overrides.forEach { payload[$0.key] = $0.value }
            return try JSONDecoder().decode(
                PlannerCalendarEvent.self,
                from: JSONSerialization.data(withJSONObject: payload)
            )
        }

        let scheduled = try decodeEvent()
        let createdToday = try decodeEvent(["created": "2026-12-08"])
        let option = try decodeEvent(["created": "2026-12-08", "option": true])
        let completed = try decodeEvent(["created": "2026-12-08", "option": true, "completed": true])
        let invoiced = try decodeEvent(["option": true, "invoice_status": "draft"])
        let deleted = try decodeEvent(["enabled": 0])

        XCTAssertEqual(scheduled.calendarAppearance(today: today), .scheduled)
        XCTAssertEqual(createdToday.calendarAppearance(today: today), .createdToday)
        XCTAssertEqual(option.calendarAppearance(today: today), .option)
        XCTAssertEqual(
            completed.calendarAppearance(today: today),
            .completed
        )
        XCTAssertEqual(invoiced.calendarAppearance(today: today), .invoiced)
        XCTAssertEqual(deleted.calendarAppearance(today: today), .deleted)
        XCTAssertEqual(invoiced.calendarStatusText(today: today), "Invoiced")
        XCTAssertEqual(deleted.calendarStatusText(today: today), "Deleted")
    }

    func testCalendarAgendaAndEmployeeAppearanceAndText() throws {
        let payload = """
        {
          "id": 32,
          "start": "2026-12-08T10:00:00Z",
          "end": "2026-12-08T11:00:00Z",
          "type": 2,
          "resources": "16,17",
          "instructions": "<b>Masked</b><br>info &amp; more"
        }
        """.data(using: .utf8)!
        let sharedAgenda = try JSONDecoder().decode(PlannerCalendarEvent.self, from: payload)
        let today = ISO8601DateFormatter().date(from: "2026-12-08T12:00:00Z")!

        XCTAssertEqual(sharedAgenda.calendarAppearance(today: today), .sharedAgenda)
        XCTAssertEqual(sharedAgenda.timelineDetail, "Masked\ninfo & more")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let employeeStart = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))
        )
        let employeeFormatter = ISO8601DateFormatter()
        let employeeToday = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 12))
        )
        let employeePayload = """
        {
          "id": 33,
          "start": "\(employeeFormatter.string(from: employeeStart))",
          "end": "\(employeeFormatter.string(from: employeeStart.addingTimeInterval(3_600)))",
          "type": 3,
          "worktype": 1,
          "resource": { "id": 16, "name": "Alex", "birthday": "2000-12-08" }
        }
        """.data(using: .utf8)!
        let employee = try JSONDecoder().decode(PlannerCalendarEvent.self, from: employeePayload)

        XCTAssertEqual(employee.calendarAppearance(today: employeeToday), .employeeBirthday)
        XCTAssertEqual(employee.timelineDetail, "Alex · Birthday")
        XCTAssertEqual(employee.calendarStatusText(today: employeeToday), "Birthday")
    }

    func testCalendarBookingTimelineTitleIncludesAvailableReferences() throws {
        let payload = """
        {
          "id": 34,
          "title": "Spot",
          "product": "Demo",
          "book_nr": 114,
          "project_nr": "2026007",
          "start": "2026-12-08T10:00:00Z",
          "end": "2026-12-08T11:00:00Z",
          "type": 1
        }
        """.data(using: .utf8)!
        let event = try JSONDecoder().decode(PlannerCalendarEvent.self, from: payload)

        XCTAssertEqual(event.timelineTitle, "Spot / Demo B#114 P#2026007")
    }

    func testCalendarTimelineAxisUsesPeriodColumnWidths() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 7)))
        let dayEnd = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: start))
        let weekEnd = try XCTUnwrap(calendar.date(byAdding: .day, value: 7, to: start))
        let monthStart = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        let nextMonth = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)))

        let dayAxis = PlannerCalendarTimelineAxis(period: .day, start: start, end: dayEnd)
        let weekAxis = PlannerCalendarTimelineAxis(period: .week, start: start, end: weekEnd)
        let monthAxis = PlannerCalendarTimelineAxis(period: .month, start: monthStart, end: nextMonth)

        XCTAssertEqual(dayAxis.columnCount, 24)
        XCTAssertEqual(dayAxis.contentWidth, 2_880)
        XCTAssertEqual(weekAxis.columnCount, 7)
        XCTAssertEqual(weekAxis.contentWidth, 868)
        XCTAssertEqual(monthAxis.columnCount, 31)
        XCTAssertEqual(monthAxis.contentWidth, 2_480)
    }

    func testCalendarTimelineInitialPositionUsesConfiguredDayStartAndWeekAnchor() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let weekStart = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 7))
        )
        let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: weekStart))
        let dayEnd = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: nextDay))
        let weekEnd = try XCTUnwrap(calendar.date(byAdding: .day, value: 7, to: weekStart))
        let dayAnchor = nextDay.addingTimeInterval(10.5 * 3_600)
        let dayPosition = plannerCalendarTimelineInitialPosition(
            period: .day,
            start: nextDay,
            end: dayEnd,
            anchor: dayAnchor,
            defaultStartMinutes: 8 * 60 + 30
        )
        let weekAnchor = try XCTUnwrap(calendar.date(byAdding: .day, value: 2, to: weekStart))
        let weekPosition = plannerCalendarTimelineInitialPosition(
            period: .week,
            start: weekStart,
            end: weekEnd,
            anchor: weekAnchor,
            defaultStartMinutes: 10 * 60
        )

        XCTAssertEqual(dayPosition.column, 8)
        XCTAssertEqual(dayPosition.fraction, 0.5, accuracy: 0.0001)
        XCTAssertEqual(weekPosition.column, 2)
        XCTAssertEqual(weekPosition.fraction, 0, accuracy: 0.0001)
    }

    func testCalendarTimelineAxisClipsEventsToVisiblePeriod() throws {
        let payload = """
        {
          "id": 31,
          "start": "2026-12-01T07:00:00Z",
          "end": "2026-12-01T11:00:00Z"
        }
        """.data(using: .utf8)!
        let event = try JSONDecoder().decode(PlannerCalendarEvent.self, from: payload)
        let start = ISO8601DateFormatter().date(from: "2026-12-01T08:00:00Z")!
        let end = ISO8601DateFormatter().date(from: "2026-12-01T10:00:00Z")!
        let axis = PlannerCalendarTimelineAxis(period: .day, start: start, end: end)

        let bounds = try XCTUnwrap(axis.eventBounds(for: event))

        XCTAssertEqual(bounds.x, 0)
        XCTAssertEqual(bounds.width, 240)
    }

    func testCalendarTimelineDragSnapsByPeriodAndKeepsOppositeResizeEndpoint() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let start = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))
        )
        let end = start.addingTimeInterval(3_600)
        let dayMove = try XCTUnwrap(
            plannerCalendarTimelineChangedRange(
                period: .day,
                start: start,
                end: end,
                mode: .move,
                deltaX: 30,
                columnWidth: 120
            )
        )
        XCTAssertEqual(dayMove.start, start.addingTimeInterval(900))
        XCTAssertEqual(dayMove.end, end.addingTimeInterval(900))

        let dayResize = try XCTUnwrap(
            plannerCalendarTimelineChangedRange(
                period: .day,
                start: start,
                end: end,
                mode: .resizeStart,
                deltaX: -60,
                columnWidth: 120
            )
        )
        XCTAssertEqual(dayResize.start, start.addingTimeInterval(-1_800))
        XCTAssertEqual(dayResize.end, end)

        let weekMove = try XCTUnwrap(
            plannerCalendarTimelineChangedRange(
                period: .week,
                start: start,
                end: end,
                mode: .move,
                deltaX: 124,
                columnWidth: 124
            )
        )
        XCTAssertEqual(
            weekMove.start,
            try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: start))
        )
        XCTAssertEqual(
            weekMove.end,
            try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: end))
        )

        XCTAssertNil(
            plannerCalendarTimelineChangedRange(
                period: .day,
                start: start,
                end: end,
                mode: .resizeEnd,
                deltaX: -120,
                columnWidth: 120
            )
        )
    }

    func testCalendarTimelineResourceMovesRespectCategoriesAndPreserveAssignments() {
        XCTAssertTrue(plannerCalendarCanMoveEvent(
            eventType: 2,
            sourceCategory: 0,
            targetCategory: 2
        ))
        XCTAssertTrue(plannerCalendarCanMoveEvent(
            eventType: 1,
            sourceCategory: 0,
            targetCategory: 0
        ))
        XCTAssertFalse(plannerCalendarCanMoveEvent(
            eventType: 1,
            sourceCategory: 0,
            targetCategory: 1
        ))
        XCTAssertFalse(plannerCalendarCanMoveEvent(
            eventType: 1,
            sourceCategory: 1,
            targetCategory: 1
        ))
        XCTAssertTrue(plannerCalendarCanMoveEvent(
            eventType: 3,
            sourceCategory: 1,
            targetCategory: 1
        ))
        XCTAssertTrue(plannerCalendarCanMoveEvent(
            eventType: 5,
            sourceCategory: 2,
            targetCategory: 2
        ))
        XCTAssertFalse(plannerCalendarCanMoveEvent(
            eventType: 5,
            sourceCategory: 2,
            targetCategory: 0
        ))

        XCTAssertEqual(
            plannerCalendarMovedResources(
                resources: "10, 11",
                resourceID: 10,
                sourceResourceID: 10,
                targetResourceID: 20
            ),
            "11,20"
        )
        XCTAssertEqual(
            plannerCalendarMovedResources(
                resources: nil,
                resourceID: 10,
                sourceResourceID: nil,
                targetResourceID: 20
            ),
            "20"
        )
    }

    func testCalendarTimelineUsesCompactHeightsForAgendaEmployeeAndEquipment() {
        XCTAssertEqual(plannerCalendarEventHeight(for: 1), 44)
        XCTAssertEqual(plannerCalendarEventHeight(for: 2), 20)
        XCTAssertEqual(plannerCalendarEventHeight(for: 3), 20)
        XCTAssertEqual(plannerCalendarEventHeight(for: 5), 20)
        XCTAssertEqual(plannerCalendarEventHeight(for: nil), 44)
    }

    func testCalendarFeedSkipsFractionalOperatorGridDuplicateIDs() throws {
        let payload = """
        [
          {
            "id": 91.4,
            "title": "Studio booking",
            "start": "2026-12-01T10:00:00Z",
            "end": "2026-12-01T12:00:00Z",
            "type": 0
          },
          {
            "id": 92,
            "title": "Employee shift",
            "start": "2026-12-01T10:00:00Z",
            "end": "2026-12-01T12:00:00Z",
            "type": 1
          }
        ]
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(PlannerCalendarEventsEnvelope.self, from: payload)
        let events = response.events.filter { $0.eventType != 0 }

        XCTAssertEqual(events.map(\.id), [92])
        XCTAssertEqual(events.first?.displayTitle, "Employee shift")
    }

    func testCalendarEventDateRejectsMissingOffsetAndUnsupportedFractionPrecision() throws {
        let invalidEvents = [
            """
            {
              "id": 1,
              "start": "2026-12-01T10:00:00",
              "end": "2026-12-01T12:00:00Z"
            }
            """,
            """
            {
              "id": 2,
              "start": "2026-12-01T10:00:00.000000Z",
              "end": "2026-12-01T12:00:00Z"
            }
            """
        ]

        for invalidEvent in invalidEvents {
            let data = try XCTUnwrap(invalidEvent.data(using: .utf8))
            XCTAssertThrowsError(try JSONDecoder().decode(PlannerCalendarEvent.self, from: data))
        }
    }

    func testCalendarAPIFormatsRequestBoundariesInUtcWithMilliseconds() throws {
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = TimeZone(secondsFromGMT: 0)
        components.year = 2026
        components.month = 12
        components.day = 1
        components.hour = 10
        components.minute = 15
        let date = try XCTUnwrap(components.calendar?.date(from: components))

        XCTAssertEqual(PlannerAPI.apiDateString(date), "2026-12-01T10:15:00.000Z")
    }

    func testDecodesProjectWithArrayAccountAsNoAccount() throws {
        let json = """
        {
          "data": [
            {
              "id": 43,
              "project_nr": 2026008,
              "account": []
            }
          ],
          "current_page": 1,
          "last_page": 1
        }
        """.data(using: .utf8)!

        let page = try JSONDecoder().decode(PlannerProjectPage.self, from: json)

        XCTAssertEqual(page.data.count, 1)
        XCTAssertNil(page.data[0].accountName)
    }

    func testDecodesProjectDetailsWithLaravelRelationShapes() throws {
        let json = """
        {
          "data": {
            "id": 42,
            "project_nr": 2026007,
            "status": 1,
            "rate_id": "8",
            "fixed_price": "1250.00",
            "account": [],
            "agency": { "name": "Example agency" },
            "production_company": null,
            "account_id": "71",
            "agency_id": 72,
            "title": "Winter campaign",
            "created": "2026-12-01T00:00:00.000000Z",
            "due_date": "2026-12-31T00:00:00.000000Z",
            "updated_at": "2026-12-01T12:34:56.000000Z"
          }
        }
        """.data(using: .utf8)!
        let project = try JSONDecoder().decode(
            TestProjectDetailsEnvelope.self,
            from: json
        ).data

        XCTAssertEqual(project.projectNumber, 2026007)
        XCTAssertEqual(project.account?.name, nil)
        XCTAssertEqual(project.agency?.name, "Example agency")
        XCTAssertEqual(project.rateID, 8)
        XCTAssertEqual(project.fixedPrice, "1250.00")
        XCTAssertEqual(project.accountID, 71)
        XCTAssertEqual(project.agencyID, 72)
        XCTAssertEqual(project.productionCompanyID, nil)
        XCTAssertEqual(project.updatedAt, "2026-12-01T12:34:56.000000Z")
    }

    func testDecodesRateListWithLaravelBooleanFormats() throws {
        let json = """
        [
          { "id": "8", "name": "Standard", "selected": 1 },
          { "id": 9, "name": "Reduced", "selected": "0" }
        ]
        """.data(using: .utf8)!

        let rates = try JSONDecoder().decode([PlannerRate].self, from: json)

        XCTAssertEqual(rates.map(\.id), [8, 9])
        XCTAssertEqual(rates.map(\.isDefault), [true, false])
    }

    func testRecognizesConflictEnvelopeOnSuccessfulHTTPStatus() {
        let api = PlannerAPI()

        XCTAssertTrue(api.isConflict(
            statusCode: 200,
            payload: ["status": "conflict", "message": "Changed elsewhere"]
        ))
        XCTAssertEqual(
            api.formatBackendMessage("Changed elsewhere<br>Reload the record."),
            "Changed elsewhere\nReload the record."
        )
    }

    func testVersionedMutationKeepsTheOriginalTimestampUnchanged() throws {
        let api = PlannerAPI()
        let snapshot = "2026-12-01T10:20:30.123456Z"

        let payload = try api.versionedMutationPayload(
            ["name": "Changed"],
            updatedAt: snapshot,
            recordName: "client"
        )

        XCTAssertEqual(payload["updated_at"] as? String, snapshot)
        XCTAssertThrowsError(try api.versionedMutationPayload(
            [:],
            updatedAt: nil,
            recordName: "client"
        ))
    }

    func testDecodesClientsAndClientContactsUsingLaravelFieldNames() throws {
        let json = """
        {
          "data": [
            {
              "id": 71,
              "name": "Example client",
              "relation_nr": "4207",
              "updated_at": "2026-12-01T10:20:30.000000Z",
              "address": "Main Street 1",
              "pcode": "1000 AA",
              "city": "Amsterdam",
              "country_code": "NL",
              "phone_nr1": "+31 20 1234567",
              "email": "office@example.test",
              "enabled": 1
            }
          ],
          "current_page": 1,
          "last_page": 2
        }
        """.data(using: .utf8)!

        let page = try JSONDecoder().decode(PlannerClientPage.self, from: json)

        XCTAssertEqual(page.lastPage, 2)
        XCTAssertEqual(page.data[0].relationNumber, 4207)
        XCTAssertEqual(page.data[0].city, "Amsterdam")

        let detailsJSON = """
        {
          "data": {
            "id": 71,
            "name": "Example client",
            "relation_nr": 4207,
            "country_code": "NL",
            "updated_at": "2026-12-01T10:20:30.000000Z",
            "contacts": [
              {
                "id": 91,
                "display_name": "Alex Example",
                "function": "Producer",
                "email": "alex@example.test",
                "phone_nr": "+31 20 7654321",
                "mobile_nr": "+31 6 12345678"
              }
            ]
          }
        }
        """.data(using: .utf8)!
        let details = try JSONDecoder().decode(
            TestClientDetailsEnvelope.self,
            from: detailsJSON
        ).data

        XCTAssertEqual(details.contacts.first?.name, "Alex Example")
        XCTAssertEqual(details.contacts.first?.mobile, "+31 6 12345678")
        XCTAssertEqual(details.updatedAt, "2026-12-01T10:20:30.000000Z")

        let contactsJSON = """
        {
          "data": [
            {
              "id": 91,
              "first_name": "Alex",
              "last_name": "Example",
              "display_name": "Alex Example",
              "relation_id": 71,
              "enabled": 1,
              "updated_at": "2026-12-01T10:20:30.000000Z",
              "function": "Producer",
              "email": "alex@example.test",
              "phone_nr": "+31 20 7654321",
              "mobile_nr": "+31 6 12345678",
              "relation": { "name": "Example client" }
            }
          ],
          "current_page": 1,
          "last_page": 1
        }
        """.data(using: .utf8)!
        let contactPage = try JSONDecoder().decode(PlannerContactPage.self, from: contactsJSON)
        XCTAssertEqual(contactPage.data.first?.clientName, "Example client")
        XCTAssertEqual(contactPage.data.first?.firstName, "Alex")
        XCTAssertEqual(contactPage.data.first?.lastName, "Example")
        XCTAssertEqual(contactPage.data.first?.relationID, 71)
        XCTAssertEqual(contactPage.data.first?.updatedAt, "2026-12-01T10:20:30.000000Z")
    }

    func testDecodesCountryListForClientEditor() throws {
        let json = """
        {
          "data": [
            {
              "code": "NL",
              "name": "Netherlands",
              "currency_code": "EUR",
              "symbol": "€"
            }
          ]
        }
        """.data(using: .utf8)!

        let countries = try JSONDecoder().decode(TestCountriesEnvelope.self, from: json).data

        XCTAssertEqual(countries.first?.id, "NL")
        XCTAssertEqual(countries.first?.name, "Netherlands")
        XCTAssertEqual(countries.first?.currencyCode, "EUR")
        XCTAssertEqual(countries.first?.currencySymbol, "€")
    }

    func testPlannerSessionCanBePersistedAsCodableData() throws {
        let company = PlannerCompany(id: 7, name: "Example", shortName: "EX", imageFilename: nil)
        let session = PlannerSession(
            token: "session-token",
            tokenType: "Bearer",
            companies: [company],
            activeCompany: company
        )

        let restored = try JSONDecoder().decode(
            PlannerSession.self,
            from: JSONEncoder().encode(session)
        )

        XCTAssertEqual(restored.token, "session-token")
        XCTAssertEqual(restored.activeCompany, company)
    }
}

private struct TestProjectDetailsEnvelope: Decodable {
    let data: PlannerProjectDetails
}

private struct TestCountriesEnvelope: Decodable {
    let data: [PlannerCountry]
}
