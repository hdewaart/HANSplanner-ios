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
        let logoURL = PlannerAPI.companyImageURL(filename: "company-logo.png")
        XCTAssertEqual(logoURL.host, PlannerAPI.baseURL.host)
        XCTAssertEqual(logoURL.path, "/images/company/company-logo.png")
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

    func testDecodesProjectBroadcastChangesAndRejectsInvalidPayloads() {
        let change = decodeProjectBroadcastChange(#"{"id":"42","action":"updated"}"#)

        XCTAssertEqual(
            change,
            PlannerProjectBroadcastChange(projectID: 42, action: .updated)
        )
        XCTAssertNil(decodeProjectBroadcastChange(["id": 0, "action": "deleted"]))
        XCTAssertNil(decodeProjectBroadcastChange(["id": 42, "action": "renamed"]))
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

    func testCalendarFullWorkdayUsesConfiguredLocalTimesOnEachDate() throws {
        let calendar = Calendar.current
        let start = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 6, day: 8, hour: 7, minute: 30))
        )
        let end = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 6, day: 9, hour: 18, minute: 45))
        )

        let schedule = try XCTUnwrap(
            plannerCalendarApplyingFullWorkday(
                start: start,
                end: end,
                workdayStartMinutes: 9 * 60,
                workdayEndMinutes: 17 * 60
            )
        )

        XCTAssertEqual(calendar.component(.day, from: schedule.start), 8)
        XCTAssertEqual(calendar.component(.hour, from: schedule.start), 9)
        XCTAssertEqual(calendar.component(.minute, from: schedule.start), 0)
        XCTAssertEqual(calendar.component(.day, from: schedule.end), 9)
        XCTAssertEqual(calendar.component(.hour, from: schedule.end), 17)
        XCTAssertEqual(calendar.component(.minute, from: schedule.end), 0)
        XCTAssertTrue(
            plannerCalendarIsFullWorkday(
                start: schedule.start,
                end: schedule.end,
                workdayStartMinutes: 9 * 60,
                workdayEndMinutes: 17 * 60
            )
        )
        XCTAssertFalse(
            plannerCalendarIsFullWorkday(
                start: schedule.start,
                end: schedule.end,
                workdayStartMinutes: nil,
                workdayEndMinutes: 17 * 60
            )
        )
    }

    func testCalendarSearchCyclesFromNearestMatchInStartOrder() throws {
        let data = Data("""
        [
          {"id":3,"title":"Studio","start":"2026-12-03T10:00:00Z","end":"2026-12-03T11:00:00Z"},
          {"id":1,"title":"Studio","start":"2026-12-01T10:00:00Z","end":"2026-12-01T11:00:00Z"},
          {"id":2,"title":"Studio","start":"2026-12-02T10:00:00Z","end":"2026-12-02T11:00:00Z"}
        ]
        """.utf8)
        let events = try JSONDecoder().decode(PlannerCalendarEventsEnvelope.self, from: data).events
        let matches = plannerCalendarSearchEvents(events + events, query: "studio", locale: .current)
        XCTAssertEqual(matches.map(\.id), [1, 2, 3])
        let middle = try XCTUnwrap(events.first { $0.id == 2 })
        var results = PlannerCalendarSearchResults(matches: matches, referenceDate: middle.start)
        XCTAssertEqual(results.current?.id, 2)
        results.advance()
        XCTAssertEqual(results.current?.id, 3)
        results.advance()
        XCTAssertEqual(results.current?.id, 1)

        results = PlannerCalendarSearchResults()
        XCTAssertFalse(results.canAdvance)
        results.advance()
        XCTAssertNil(results.current)
    }

    func testCalendarFiltersMatchOperatorTypeAccountAndDateRange() throws {
        let data = Data("""
        [
          {
            "id":1,
            "start":"2026-12-01T10:00:00Z",
            "end":"2026-12-01T12:00:00Z",
            "type":1,
            "booked_operator_id":17,
            "account":{"id":42,"name":"Example client"}
          },
          {
            "id":2,
            "start":"2026-12-01T10:00:00Z",
            "end":"2026-12-01T12:00:00Z",
            "type":3,
            "resource_id":17,
            "account":{"id":42,"name":"Example client"}
          }
        ]
        """.utf8)
        let events = try JSONDecoder().decode(PlannerCalendarEventsEnvelope.self, from: data).events
        let calendar = Calendar(identifier: .gregorian)
        let startDate = try XCTUnwrap(calendar.date(from: DateComponents(
            timeZone: TimeZone(secondsFromGMT: 0),
            year: 2026,
            month: 12,
            day: 1
        )))
        let filters = PlannerCalendarFilters(
            operatorID: 17,
            eventType: 1,
            accountID: 42,
            startDate: startDate,
            endDate: startDate
        )

        XCTAssertEqual(events.map(\.accountID), [42, 42])
        XCTAssertTrue(filters.matches(try XCTUnwrap(events.first)))
        XCTAssertFalse(filters.matches(try XCTUnwrap(events.last)))
    }

    func testDecodesProjectDeadlinesPage() throws {
        let data = Data("""
        {
          "data":[
            {
              "id":"7",
              "project_nr":"2026007",
              "product":"Winter campaign",
              "due_date":"2026-12-01",
              "deadline_status":"overdue",
              "days_until_due":-3
            }
          ],
          "pagination":{
            "current_page":1,
            "last_page":2,
            "total":21,
            "from":1,
            "to":20
          }
        }
        """.utf8)
        let page = try JSONDecoder().decode(PlannerProjectDeadlinesPage.self, from: data)

        XCTAssertEqual(page.data.first?.projectNumber, 2026007)
        XCTAssertEqual(page.data.first?.deadlineStatus, "overdue")
        XCTAssertEqual(page.data.first?.daysUntilDue, -3)
        XCTAssertEqual(page.lastPage, 2)
        XCTAssertEqual(page.total, 21)
    }

    func testDecodesCalendarEventsFromSupportedLaravelEnvelopes() throws {
        let event = """
        {
          "id": "91",
          "title": "Studio booking",
          "product": "Winter campaign",
          "book_nr": 1204,
          "project_nr": "2026007",
          "rate_id": "8",
          "start": "2026-12-01T10:00:00.000Z",
          "end": "2026-12-01T12:30:00Z",
          "resource_id": "16",
          "resources": "16,17",
          "booked_operator_id": "17",
          "resource": { "id": 16, "name": "Studio A", "category": "0" },
          "account": { "name": "Example client" },
          "agency": { "name": "Example agency" },
          "production_company": { "name": "Example production" },
          "booked_by": "Planner",
          "client_present": "On set",
          "booked_operator": "Alex Operator",
          "created_by": "Coordinator",
          "traffic_info": "Load in<br>09:00",
          "invoice_info": "Deposit paid",
          "instructions": "Bring camera<br/>kit",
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
            XCTAssertEqual(decodedEvent.rateID, 8)
            XCTAssertEqual(decodedEvent.resourceID, 16)
            XCTAssertEqual(decodedEvent.assignedResourceIDs, Set([16, 17]))
            XCTAssertEqual(decodedEvent.bookedOperatorID, 17)
            XCTAssertEqual(decodedEvent.resourceName, "Studio A")
            XCTAssertEqual(decodedEvent.resourceCategory, 0)
            XCTAssertEqual(decodedEvent.accountName, "Example client")
            XCTAssertEqual(decodedEvent.agencyName, "Example agency")
            XCTAssertEqual(decodedEvent.productionCompanyName, "Example production")
            XCTAssertEqual(decodedEvent.bookedBy, "Planner")
            XCTAssertEqual(decodedEvent.clientPresent, "On set")
            XCTAssertEqual(decodedEvent.bookedOperator, "Alex Operator")
            XCTAssertEqual(decodedEvent.createdBy, "Coordinator")
            XCTAssertEqual(decodedEvent.plainInstructions, "Bring camera\nkit")
            XCTAssertEqual(decodedEvent.plainTrafficInfo, "Load in\n09:00")
            XCTAssertEqual(decodedEvent.plainInvoiceInfo, "Deposit paid")
            let searchLocale = Locale(identifier: "en_GB")
            for query in [
                "1204",
                "2026007",
                "Studio booking",
                "Winter campaign",
                "Example client",
                "2026-12-01",
                PlannerDateFormatting.displayDate(decodedEvent.start, locale: searchLocale)
            ] {
                XCTAssertTrue(
                    plannerCalendarEventMatchesSearch(
                        decodedEvent,
                        query: query,
                        locale: searchLocale
                    ),
                    "Expected the event to match search query: \(query)"
                )
            }
            for query in ["Example agency", "Loading bay", "17", "unmatched term"] {
                XCTAssertFalse(
                    plannerCalendarEventMatchesSearch(
                        decodedEvent,
                        query: query,
                        locale: searchLocale
                    ),
                    "Expected the event not to match search query: \(query)"
                )
            }
            XCTAssertNotNil(plannerCalendarSearchDate("2026-12-01", locale: searchLocale))
            XCTAssertNil(plannerCalendarSearchDate("31/02/2026", locale: searchLocale))
            let matches = plannerCalendarSearchEvents([decodedEvent], query: "1204", locale: searchLocale)
            var results = PlannerCalendarSearchResults(matches: matches)
            XCTAssertFalse(results.canAdvance)
            results.advance()
            XCTAssertEqual(results.current?.id, decodedEvent.id)
            XCTAssertEqual(decodedEvent.eventType, 1)
            XCTAssertEqual(plannerCalendarBookingNumberSearch(" 1204 "), 1204)
            XCTAssertNil(plannerCalendarBookingNumberSearch("0"))
            XCTAssertNil(plannerCalendarBookingNumberSearch("1204x"))
            XCTAssertEqual(
                plannerCalendarFindBookingEvent([decodedEvent], bookingNumber: 1204)?.id,
                decodedEvent.id
            )
            XCTAssertFalse(decodedEvent.completed)
            XCTAssertTrue(decodedEvent.maintenance)
            XCTAssertEqual(decodedEvent.leadTimeMinutes, 75)
            XCTAssertEqual(decodedEvent.bumperTimeMinutes, 10)
            XCTAssertEqual(decodedEvent.cleanupTimeMinutes, 20)
            XCTAssertEqual(decodedEvent.updatedAt, "2026-11-30T12:00:00.000000Z")
        }

        let nonBookingEvent = try JSONDecoder().decode(
            PlannerCalendarEventsEnvelope.self,
            from: Data(
                "{\"events\":[\(event.replacingOccurrences(of: "\"type\": \"1\"", with: "\"type\": \"2\""))]}"
                    .utf8
            )
        ).events
        XCTAssertNil(plannerCalendarFindBookingEvent(nonBookingEvent, bookingNumber: 1204))
    }

    func testDecodesCalendarResourcesFromLaravelArray() throws {
        let json = """
        [
          {
            "id": "16",
            "name": "Studio A",
            "category": "0",
            "allow_editing": "1",
            "check_availability": "0",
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
        XCTAssertEqual(resource.allowEditing, true)
        XCTAssertEqual(resource.checkAvailability, false)
        XCTAssertEqual(resource.position, 3)
        XCTAssertEqual(resource.groupKey, "custom:2:Studios")
        XCTAssertEqual(resource.groupSortKey, "002:custom:2:Studios")
        XCTAssertEqual(resource.groupLabel, "Studios")
        XCTAssertFalse(resource.nameIsFallback)

        let fallbackJSON = """
        [{"id": 17}]
        """.data(using: .utf8)!
        let fallbackResource = try XCTUnwrap(
            JSONDecoder().decode([PlannerCalendarResource].self, from: fallbackJSON).first
        )

        XCTAssertEqual(fallbackResource.name, "Resource 17")
        XCTAssertTrue(fallbackResource.nameIsFallback)
    }

    func testDecodesCalendarBookingChoicesForCopyWorkflow() throws {
        let json = """
        {
          "data": [
            {
              "id": 91,
              "book_nr": "1204",
              "product": "Studio shoot",
              "title": "Product launch",
              "created": "2026-12-01",
              "project_nr": 2026007,
              "project_id": "71",
              "facility_id": "18",
              "description": "Original description",
              "advertiser": "Example advertiser",
              "rate_id": 8,
              "account": {"id": 4, "name": "Example client"},
              "agency": {"id": 5, "name": "Example agency"},
              "production_company": {"id": 6, "name": "Example production"}
            }
          ],
          "hasMore": true
        }
        """.data(using: .utf8)!

        let result = try JSONDecoder().decode(PlannerBookingChoices.self, from: json)
        let booking = try XCTUnwrap(result.data.first)

        XCTAssertTrue(result.hasMore)
        XCTAssertEqual(booking.id, 91)
        XCTAssertEqual(booking.number, 1204)
        XCTAssertEqual(booking.projectNumber, 2026007)
        XCTAssertEqual(booking.projectID, 71)
        XCTAssertEqual(booking.facilityID, 18)
        XCTAssertEqual(booking.accountID, 4)
        XCTAssertEqual(booking.agencyID, 5)
        XCTAssertEqual(booking.productionCompanyID, 6)
        XCTAssertEqual(booking.rateID, 8)
        XCTAssertEqual(booking.displayTitle, "Studio shoot")
    }

    func testDecodesCalendarBookingChoicesWithArrayRelations() throws {
        let json = """
        {
          "data": [
            {
              "id": 92,
              "book_nr": 1205,
              "account_id": 4,
              "agency_id": 5,
              "production_company_id": 6,
              "account": [],
              "agency": [],
              "production_company": []
            }
          ],
          "hasMore": false
        }
        """.data(using: .utf8)!

        let booking = try XCTUnwrap(
            JSONDecoder().decode(PlannerBookingChoices.self, from: json).data.first
        )

        XCTAssertEqual(booking.accountID, 4)
        XCTAssertEqual(booking.agencyID, 5)
        XCTAssertEqual(booking.productionCompanyID, 6)
        XCTAssertNil(booking.accountName)
        XCTAssertNil(booking.agencyName)
        XCTAssertNil(booking.productionCompanyName)
    }

    func testEmployeeEventRequestKeepsOriginalTimesForValidation() throws {
        let formatter = ISO8601DateFormatter()
        let originalStart = try XCTUnwrap(formatter.date(from: "2026-12-08T09:00:00Z"))
        let originalEnd = try XCTUnwrap(formatter.date(from: "2026-12-08T17:00:00Z"))
        let eventData = """
        {
          "id": 31,
          "type": 3,
          "start": "2026-12-08T09:00:00Z",
          "end": "2026-12-08T17:00:00Z",
          "resource_id": 44,
          "updated_at": "2026-12-01T10:00:00Z"
        }
        """.data(using: .utf8)!
        let event = try JSONDecoder().decode(PlannerCalendarEvent.self, from: eventData)
        let requestedStart = try XCTUnwrap(formatter.date(from: "2026-12-09T10:00:00Z"))
        let requestedEnd = try XCTUnwrap(formatter.date(from: "2026-12-09T18:00:00Z"))

        let fields = plannerCalendarEmployeeEventRequestFields(
            event: event,
            start: requestedStart,
            end: requestedEnd,
            resourceID: 45,
            worktype: 1
        )

        XCTAssertEqual(fields["type"] as? Int, 3)
        XCTAssertEqual(fields["resource_id"] as? Int, 45)
        XCTAssertEqual(fields["resources"] as? String, "45")
        XCTAssertEqual(fields["worktype"] as? Int, 1)
        XCTAssertEqual(fields["booked_start"] as? String, PlannerAPI.apiDateString(requestedStart))
        XCTAssertEqual(fields["booked_end"] as? String, PlannerAPI.apiDateString(requestedEnd))
        XCTAssertEqual(fields["org_booked_start"] as? String, PlannerAPI.apiDateString(originalStart))
        XCTAssertEqual(fields["org_booked_end"] as? String, PlannerAPI.apiDateString(originalEnd))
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

        let zoomedDayAxis = PlannerCalendarTimelineAxis(
            period: .day,
            start: start,
            end: dayEnd,
            zoomScale: 1.5
        )
        let zoomedWeekAxis = PlannerCalendarTimelineAxis(
            period: .week,
            start: start,
            end: weekEnd,
            zoomScale: 1.5
        )
        let zoomedMonthAxis = PlannerCalendarTimelineAxis(
            period: .month,
            start: monthStart,
            end: nextMonth,
            zoomScale: 1.5
        )

        XCTAssertEqual(zoomedDayAxis.columnWidth, 180)
        XCTAssertEqual(zoomedWeekAxis.columnWidth, 186)
        XCTAssertEqual(zoomedMonthAxis.columnWidth, 120)
    }

    func testCalendarTimelineNowPositionOnlyAppearsWithinSelectedDay() throws {
        let start = ISO8601DateFormatter().date(from: "2026-12-01T00:00:00Z")!
        let end = start.addingTimeInterval(24 * 3_600)
        let dayAxis = PlannerCalendarTimelineAxis(period: .day, start: start, end: end)
        let now = start.addingTimeInterval(9 * 3_600 + 15 * 60)

        XCTAssertEqual(
            try XCTUnwrap(dayAxis.nowPosition(for: now)),
            CGFloat(9.25),
            accuracy: 0.0001
        )
        XCTAssertNil(dayAxis.nowPosition(for: start.addingTimeInterval(-1)))
        XCTAssertNil(dayAxis.nowPosition(for: end))

        let weekAxis = PlannerCalendarTimelineAxis(period: .week, start: start, end: end)
        XCTAssertNil(weekAxis.nowPosition(for: now))
    }

    func testCalendarTimelineSearchScrollOffsetCentersEventInVisibleGrid() {
        XCTAssertEqual(
            plannerCalendarTimelineSearchScrollOffset(
                eventX: 1_200,
                viewportWidth: 400,
                resourceColumnWidth: 140
            ),
            930,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            plannerCalendarTimelineSearchScrollOffset(
                eventX: 100,
                viewportWidth: 400,
                resourceColumnWidth: 140
            ),
            0
        )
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

    func testCalendarTimelineRebasesAcrossMonthEdgesWithoutMovingTheVisibleDate() throws {
        let calendar = Calendar.current
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 15)))
        let range = PlannerCalendarPeriod.month.timelineWindow(around: anchor)
        let axis = PlannerCalendarTimelineAxis(period: .month, start: range.start, end: range.end)
        let viewportWidth: CGFloat = 400
        let maxOffset = axis.contentWidth - viewportWidth

        XCTAssertNil(axis.windowShiftAnchor(offset: maxOffset / 2, viewportWidth: viewportWidth))
        for offset in [45, maxOffset - 45] as [CGFloat] {
            let nextAnchor = try XCTUnwrap(axis.windowShiftAnchor(offset: offset, viewportWidth: viewportWidth))
            let nextRange = PlannerCalendarPeriod.month.timelineWindow(around: nextAnchor)
            let nextAxis = PlannerCalendarTimelineAxis(period: .month, start: nextRange.start, end: nextRange.end)
            let newOffset = axis.rebasedScrollOffset(offset, newStart: nextRange.start)
            let oldColumn = offset / axis.columnWidth
            let newColumn = newOffset / nextAxis.columnWidth

            XCTAssertNotEqual(nextRange.start, range.start)
            XCTAssertEqual(axis.date(atColumn: Int(oldColumn)), nextAxis.date(atColumn: Int(newColumn)))
            XCTAssertEqual(oldColumn - oldColumn.rounded(.down), newColumn - newColumn.rounded(.down), accuracy: 0.001)
            XCTAssertNil(nextAxis.windowShiftAnchor(offset: newOffset, viewportWidth: viewportWidth))
        }
    }

    func testDayTimelineStillStartsAtConfiguredHourWithPreviousDayInWindow() throws {
        let calendar = Calendar.current
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8)))
        let range = PlannerCalendarPeriod.day.timelineWindow(around: anchor)
        let axis = PlannerCalendarTimelineAxis(period: .day, start: range.start, end: range.end)
        let position = plannerCalendarTimelineInitialPosition(
            period: .day,
            start: range.start,
            end: range.end,
            anchor: anchor,
            defaultStartMinutes: 8 * 60 + 30
        )
        let expected = try XCTUnwrap(calendar.date(bySettingHour: 8, minute: 30, second: 0, of: anchor))

        XCTAssertEqual(axis.date(atColumn: position.column).addingTimeInterval(Double(position.fraction) * 3_600), expected)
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

    func testOperatorBarSitsInsideShiftWithLongestOverlap() throws {
        let payload = """
        [
          {"id":1,"type":3,"start":"2026-12-01T08:00:00Z","end":"2026-12-01T11:00:00Z"},
          {"id":2,"type":3,"start":"2026-12-01T09:00:00Z","end":"2026-12-01T13:00:00Z"},
          {"id":3,"type":1,"start":"2026-12-01T10:00:00Z","end":"2026-12-01T12:00:00Z"}
        ]
        """.data(using: .utf8)!
        let events = try JSONDecoder().decode(PlannerCalendarEventsEnvelope.self, from: payload).events
        let axis = PlannerCalendarTimelineAxis(period: .day, start: events[0].start, end: events[1].end)
        let blocks = [
            PlannerCalendarTimelineBlock(event: events[0], x: 0, y: 4, width: 360, height: 20),
            PlannerCalendarTimelineBlock(event: events[1], x: 120, y: 26, width: 480, height: 20)
        ]
        let frame = try XCTUnwrap(axis.operatorBarFrame(for: events[2], blocks: blocks, rowHeight: 52))
        XCTAssertEqual(frame, CGRect(x: 240, y: 39, width: 240, height: 6))

        let single = try XCTUnwrap(axis.operatorBarFrame(for: events[2], blocks: [blocks[1]], rowHeight: 80))
        XCTAssertEqual(single.maxY, blocks[1].y + blocks[1].height - 1)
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

        let card = PlannerProject(details: project)
        XCTAssertEqual(card.id, 42)
        XCTAssertEqual(card.projectNumber, 2026007)
        XCTAssertEqual(card.accountName, nil)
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

    func testDecodesCalendarSubFacilities() throws {
        let json = """
        [
          { "id": "18", "name": "Green room" },
          { "id": 19, "name": "Make-up room" }
        ]
        """.data(using: .utf8)!

        let facilities = try JSONDecoder().decode([PlannerFacility].self, from: json)

        XCTAssertEqual(facilities.map(\.id), [18, 19])
        XCTAssertEqual(facilities.map(\.name), ["Green room", "Make-up room"])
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
        XCTAssertFalse(page.data[0].nameIsFallback)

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
        XCTAssertFalse(details.nameIsFallback)
        XCTAssertFalse(details.contacts.first?.nameIsFallback ?? true)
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
        XCTAssertFalse(contactPage.data.first?.nameIsFallback ?? true)
        XCTAssertEqual(contactPage.data.first?.updatedAt, "2026-12-01T10:20:30.000000Z")
    }

    func testMissingClientAndContactNamesAreMarkedAsFallbacks() throws {
        let clientsJSON = """
        {
          "data": [{"id": 701}],
          "current_page": 1,
          "last_page": 1
        }
        """.data(using: .utf8)!
        let client = try JSONDecoder().decode(PlannerClientPage.self, from: clientsJSON).data[0]

        XCTAssertEqual(client.name, "Client 701")
        XCTAssertTrue(client.nameIsFallback)

        let clientDetailsJSON = """
        {
          "data": {"id": 702}
        }
        """.data(using: .utf8)!
        let clientDetails = try JSONDecoder().decode(
            TestClientDetailsEnvelope.self,
            from: clientDetailsJSON
        ).data

        XCTAssertEqual(clientDetails.name, "Client 702")
        XCTAssertTrue(clientDetails.nameIsFallback)

        let contactsJSON = """
        {
          "data": [{"id": 901}],
          "current_page": 1,
          "last_page": 1
        }
        """.data(using: .utf8)!
        let contact = try JSONDecoder().decode(PlannerContactPage.self, from: contactsJSON).data[0]

        XCTAssertEqual(contact.name, "Contact 901")
        XCTAssertTrue(contact.nameIsFallback)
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
            user: nil,
            companies: [company],
            activeCompany: company
        )

        let restored = try JSONDecoder().decode(
            PlannerSession.self,
            from: JSONEncoder().encode(session)
        )

        XCTAssertEqual(restored.token, "session-token")
        XCTAssertEqual(restored.activeCompany, company)
        XCTAssertNil(restored.user)
    }

    func testPlannerSessionPersistsAccountProfile() throws {
        let company = PlannerCompany(id: 7, name: "Example", shortName: "EX", imageFilename: nil)
        let user = PlannerUser(
            id: 12,
            name: "Alex Example",
            email: "alex@example.test",
            emailVerified: true
        )
        let session = PlannerSession(
            token: "session-token",
            tokenType: "Bearer",
            user: user,
            companies: [company],
            activeCompany: company
        )

        let restored = try JSONDecoder().decode(
            PlannerSession.self,
            from: JSONEncoder().encode(session)
        )

        XCTAssertEqual(restored.user?.name, "Alex Example")
        XCTAssertEqual(restored.user?.email, "alex@example.test")
        XCTAssertEqual(restored.user?.emailVerified, true)
    }

    func testCalendarRealtimeUsesTLSAndDisablesCustomAPIHostsByDefault() throws {
        let defaultURL = PlannerCalendarRealtimeConfiguration.webSocketURL(
            apiBaseURL: URL(string: "https://dev.hansplanner.com")!,
            info: [:],
            defaultHost: "dev.hansplanner.com"
        )
        XCTAssertEqual(defaultURL?.scheme, "wss")
        XCTAssertEqual(defaultURL?.host, "dev.hansplanner.com")
        XCTAssertEqual(defaultURL?.port, 443)
        XCTAssertEqual(defaultURL?.path, "/app/\(PlannerCalendarRealtimeConfiguration.publicClientKey)")

        let customURL = PlannerCalendarRealtimeConfiguration.webSocketURL(
            apiBaseURL: URL(string: "https://planner.local")!,
            info: [:],
            defaultHost: "dev.hansplanner.com"
        )
        XCTAssertNil(customURL)
    }

    func testDebugAPIUsesReleaseHostWhenReleaseEnvironmentIsSet() {
        let url = PlannerAPI.resolveBaseURL(
            arguments: [],
            environment: ["HANSPLANNER_USE_RELEASE": "true"]
        )

        XCTAssertEqual(url.host, "hansplanner.com")
    }

    func testDebugAPIUsesDevelopmentHostByDefault() {
        let url = PlannerAPI.resolveBaseURL(arguments: [], environment: [:])

        XCTAssertEqual(url.host, "dev.hansplanner.com")
    }
}

private struct TestProjectDetailsEnvelope: Decodable {
    let data: PlannerProjectDetails
}

private struct TestCountriesEnvelope: Decodable {
    let data: [PlannerCountry]
}
