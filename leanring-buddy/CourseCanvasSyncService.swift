//
//  CourseCanvasSyncService.swift
//  leanring-buddy
//
//  Canvas API sync and Keychain token storage for course workspaces.
//

import Foundation
import Security

enum CourseCanvasSyncError: LocalizedError {
    case invalidResponse
    case missingAccessToken
    case requestFailed(Int)
    case tokenStorageFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Canvas sent a response Clicky could not read."
        case .missingAccessToken:
            return "Canvas needs an access token."
        case let .requestFailed(statusCode):
            return "Canvas returned HTTP \(statusCode)."
        case let .tokenStorageFailed(status):
            return "Keychain returned status \(status)."
        }
    }
}

struct CourseCanvasSyncService {
    private let urlSession: URLSession
    private let dateParser = CanvasDateParser()

    init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
    }

    func syncCourse(
        baseURL: URL,
        courseID: String,
        courseNameFallback: String,
        accessToken: String
    ) async throws -> CanvasCourseContext {
        guard !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CourseCanvasSyncError.missingAccessToken
        }

        let requestFactory = CanvasAPIRequestFactory(baseURL: baseURL)
        let courseResponse = try await fetchCourse(
            requestFactory: requestFactory,
            courseID: courseID,
            accessToken: accessToken
        )
        let assignmentResponses = try await fetchAssignments(
            requestFactory: requestFactory,
            courseID: courseID,
            accessToken: accessToken
        )
        let gradeSignal = await fetchGradeSignal(
            requestFactory: requestFactory,
            courseID: courseID,
            accessToken: accessToken
        )
        let courseResources = await fetchCourseResources(
            requestFactory: requestFactory,
            courseID: courseID,
            accessToken: accessToken
        )
        let now = Date()
        let courseName = courseResponse.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? courseResponse.name ?? courseNameFallback
            : courseNameFallback
        let upcomingItems = assignmentResponses
            .map(canvasUpcomingItem)
            .upcomingCanvasItems(relativeTo: now)

        return CanvasCourseContext(
            syncState: .connected,
            course: CanvasCourseLink(
                baseURLString: normalizedBaseURLString(from: baseURL),
                courseID: courseResponse.id.isEmpty ? courseID : courseResponse.id,
                courseName: courseName,
                connectedAt: now,
                lastSyncedAt: now
            ),
            upcomingItems: upcomingItems,
            endpointPlan: CanvasAPIEndpointPlan(),
            updatedAt: now,
            lastErrorMessage: nil,
            gradeSignal: gradeSignal,
            resources: courseResources
        )
    }

    func discoverCourses(
        baseURL: URL,
        accessToken: String
    ) async throws -> [CanvasDiscoveredCourse] {
        guard !accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CourseCanvasSyncError.missingAccessToken
        }

        let requestFactory = CanvasAPIRequestFactory(baseURL: baseURL)
        guard var nextRequest = requestFactory.coursesRequest(accessToken: accessToken) else {
            throw CourseCanvasSyncError.invalidResponse
        }

        var courseResponses: [CanvasListedCourseResponse] = []
        var pageCount = 0
        let maxPageCount = 10

        while pageCount < maxPageCount {
            let (coursePage, httpResponse) = try await decodedCanvasResponseWithHTTPResponse(
                [CanvasListedCourseResponse].self,
                request: nextRequest
            )
            courseResponses.append(contentsOf: coursePage)
            pageCount += 1

            guard let requestForNextPage = nextPageRequest(
                from: httpResponse,
                preservingHeadersFrom: nextRequest
            ) else {
                break
            }
            nextRequest = requestForNextPage
        }

        return courseResponses
            .map { discoveredCourse(for: $0, baseURL: baseURL) }
            .sorted { leftCourse, rightCourse in
                leftCourse.displayName.localizedStandardCompare(rightCourse.displayName) == .orderedAscending
            }
    }

    private func fetchCourse(
        requestFactory: CanvasAPIRequestFactory,
        courseID: String,
        accessToken: String
    ) async throws -> CanvasCourseResponse {
        guard let request = requestFactory.courseRequest(courseID: courseID, accessToken: accessToken) else {
            throw CourseCanvasSyncError.invalidResponse
        }

        return try await decodedCanvasResponse(CanvasCourseResponse.self, request: request)
    }

    private func fetchAssignments(
        requestFactory: CanvasAPIRequestFactory,
        courseID: String,
        accessToken: String
    ) async throws -> [CanvasAssignmentResponse] {
        guard var nextRequest = requestFactory.assignmentsRequest(courseID: courseID, accessToken: accessToken) else {
            throw CourseCanvasSyncError.invalidResponse
        }

        var allAssignments: [CanvasAssignmentResponse] = []
        var pageCount = 0
        let maxPageCount = 20

        while pageCount < maxPageCount {
            let (assignmentPage, httpResponse) = try await decodedCanvasResponseWithHTTPResponse(
                [CanvasAssignmentResponse].self,
                request: nextRequest
            )
            allAssignments.append(contentsOf: assignmentPage)
            pageCount += 1

            guard let requestForNextPage = nextPageRequest(
                from: httpResponse,
                preservingHeadersFrom: nextRequest
            ) else {
                break
            }
            nextRequest = requestForNextPage
        }

        return allAssignments
    }

    private func fetchGradeSignal(
        requestFactory: CanvasAPIRequestFactory,
        courseID: String,
        accessToken: String
    ) async -> CanvasGradeSignal {
        do {
            guard let request = requestFactory.enrollmentsRequest(courseID: courseID, accessToken: accessToken) else {
                return .unavailable(message: "Canvas grade endpoint unavailable.")
            }

            let enrollments = try await decodedCanvasResponse([CanvasEnrollmentResponse].self, request: request)
            guard let enrollment = enrollments.first(where: { enrollment in
                enrollment.type == "StudentEnrollment" || enrollment.grades != nil
            }) else {
                return .unavailable(message: "Canvas did not return a student grade for this course.")
            }

            guard let grades = enrollment.grades,
                  grades.hasVisibleGradeSignal else {
                return .unavailable(message: "Canvas did not return permissioned grade data.")
            }

            return CanvasGradeSignal(
                state: .available,
                currentGrade: grades.currentGrade,
                currentScore: grades.currentScore,
                finalGrade: grades.finalGrade,
                finalScore: grades.finalScore,
                htmlURLString: grades.htmlURLString,
                message: nil,
                updatedAt: Date()
            )
        } catch {
            return .unavailable(message: "Canvas did not return permissioned grade data.")
        }
    }

    private func fetchCourseResources(
        requestFactory: CanvasAPIRequestFactory,
        courseID: String,
        accessToken: String
    ) async -> [CanvasCourseResource] {
        var resources: [CanvasCourseResource] = []

        if let moduleResources = try? await fetchModuleResources(
            requestFactory: requestFactory,
            courseID: courseID,
            accessToken: accessToken
        ) {
            resources.append(contentsOf: moduleResources)
        }

        if let pageResources = try? await fetchPageResources(
            requestFactory: requestFactory,
            courseID: courseID,
            accessToken: accessToken
        ) {
            resources.append(contentsOf: pageResources)
        }

        if let fileResources = try? await fetchFileResources(
            requestFactory: requestFactory,
            courseID: courseID,
            accessToken: accessToken
        ) {
            resources.append(contentsOf: fileResources)
        }

        return uniqueResources(resources)
            .sorted { leftResource, rightResource in
                if leftResource.kind != rightResource.kind {
                    return leftResource.kind.sortRank < rightResource.kind.sortRank
                }
                return leftResource.title.localizedStandardCompare(rightResource.title) == .orderedAscending
            }
            .prefix(80)
            .map { $0 }
    }

    private func fetchModuleResources(
        requestFactory: CanvasAPIRequestFactory,
        courseID: String,
        accessToken: String
    ) async throws -> [CanvasCourseResource] {
        guard var nextRequest = requestFactory.modulesRequest(courseID: courseID, accessToken: accessToken) else {
            throw CourseCanvasSyncError.invalidResponse
        }

        var moduleResponses: [CanvasModuleResponse] = []
        var pageCount = 0
        let maxPageCount = 10

        while pageCount < maxPageCount {
            let (modulePage, httpResponse) = try await decodedCanvasResponseWithHTTPResponse(
                [CanvasModuleResponse].self,
                request: nextRequest
            )
            moduleResponses.append(contentsOf: modulePage)
            pageCount += 1

            guard let requestForNextPage = nextPageRequest(
                from: httpResponse,
                preservingHeadersFrom: nextRequest
            ) else {
                break
            }
            nextRequest = requestForNextPage
        }

        return moduleResponses.flatMap(canvasResources)
    }

    private func fetchPageResources(
        requestFactory: CanvasAPIRequestFactory,
        courseID: String,
        accessToken: String
    ) async throws -> [CanvasCourseResource] {
        guard var nextRequest = requestFactory.pagesRequest(courseID: courseID, accessToken: accessToken) else {
            throw CourseCanvasSyncError.invalidResponse
        }

        var pageResponses: [CanvasPageResponse] = []
        var pageCount = 0
        let maxPageCount = 10

        while pageCount < maxPageCount {
            let (page, httpResponse) = try await decodedCanvasResponseWithHTTPResponse(
                [CanvasPageResponse].self,
                request: nextRequest
            )
            pageResponses.append(contentsOf: page)
            pageCount += 1

            guard let requestForNextPage = nextPageRequest(
                from: httpResponse,
                preservingHeadersFrom: nextRequest
            ) else {
                break
            }
            nextRequest = requestForNextPage
        }

        return pageResponses.map(canvasResource)
    }

    private func fetchFileResources(
        requestFactory: CanvasAPIRequestFactory,
        courseID: String,
        accessToken: String
    ) async throws -> [CanvasCourseResource] {
        guard var nextRequest = requestFactory.filesRequest(courseID: courseID, accessToken: accessToken) else {
            throw CourseCanvasSyncError.invalidResponse
        }

        var fileResponses: [CanvasFileResponse] = []
        var pageCount = 0
        let maxPageCount = 10

        while pageCount < maxPageCount {
            let (filePage, httpResponse) = try await decodedCanvasResponseWithHTTPResponse(
                [CanvasFileResponse].self,
                request: nextRequest
            )
            fileResponses.append(contentsOf: filePage)
            pageCount += 1

            guard let requestForNextPage = nextPageRequest(
                from: httpResponse,
                preservingHeadersFrom: nextRequest
            ) else {
                break
            }
            nextRequest = requestForNextPage
        }

        return fileResponses.map(canvasResource)
    }

    private func decodedCanvasResponse<T: Decodable>(_ responseType: T.Type, request: URLRequest) async throws -> T {
        let (decodedResponse, _) = try await decodedCanvasResponseWithHTTPResponse(responseType, request: request)
        return decodedResponse
    }

    private func decodedCanvasResponseWithHTTPResponse<T: Decodable>(
        _ responseType: T.Type,
        request: URLRequest
    ) async throws -> (T, HTTPURLResponse) {
        let (data, response) = try await urlSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CourseCanvasSyncError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw CourseCanvasSyncError.requestFailed(httpResponse.statusCode)
        }

        return (try JSONDecoder().decode(T.self, from: data), httpResponse)
    }

    private func nextPageRequest(
        from httpResponse: HTTPURLResponse,
        preservingHeadersFrom currentRequest: URLRequest
    ) -> URLRequest? {
        guard let linkHeader = httpResponse.value(forHTTPHeaderField: "Link") else { return nil }

        let nextLink = linkHeader
            .split(separator: ",")
            .first { linkSegment in
                linkSegment.range(of: #"rel="next""#, options: .regularExpression) != nil
            }
        guard let nextLink,
              let startIndex = nextLink.firstIndex(of: "<"),
              let endIndex = nextLink.firstIndex(of: ">"),
              startIndex < endIndex else {
            return nil
        }

        let urlTextStartIndex = nextLink.index(after: startIndex)
        let urlText = String(nextLink[urlTextStartIndex..<endIndex])
        guard let nextURL = URL(string: urlText) else { return nil }

        var nextRequest = currentRequest
        nextRequest.url = nextURL
        return nextRequest
    }

    private func itemKind(for assignmentResponse: CanvasAssignmentResponse) -> CanvasCourseItemKind {
        let normalizedName = assignmentResponse.name.lowercased()
        if assignmentResponse.isQuizAssignment == true || normalizedName.contains("quiz") {
            return .quiz
        }
        if normalizedName.contains("exam") || normalizedName.contains("midterm") || normalizedName.contains("final") {
            return .exam
        }
        return .assignment
    }

    private func canvasUpcomingItem(for assignmentResponse: CanvasAssignmentResponse) -> CanvasUpcomingItem {
        CanvasUpcomingItem(
            id: assignmentResponse.id,
            title: assignmentResponse.name,
            kind: itemKind(for: assignmentResponse),
            dueAt: assignmentResponse.dueAt.flatMap(dateParser.date(from:)),
            pointsPossible: assignmentResponse.pointsPossible,
            htmlURLString: assignmentResponse.htmlURLString,
            lockedForUser: assignmentResponse.lockedForUser,
            sourceResource: "canvas/assignments/\(assignmentResponse.id)"
        )
    }

    private func canvasResources(for moduleResponse: CanvasModuleResponse) -> [CanvasCourseResource] {
        let moduleTitle = moduleResponse.name.isEmpty ? "Canvas module \(moduleResponse.id)" : moduleResponse.name
        let moduleResource = CanvasCourseResource(
            id: moduleResponse.id,
            title: moduleTitle,
            kind: .module,
            htmlURLString: nil,
            parentTitle: moduleResponse.state,
            mimeType: nil,
            sizeBytes: nil,
            lockedForUser: moduleResponse.state == "locked",
            updatedAt: nil,
            sourceResource: "canvas/modules/\(moduleResponse.id)"
        )
        let itemResources = moduleResponse.items?
            .compactMap { canvasResource(for: $0, parentTitle: moduleTitle) } ?? []
        return [moduleResource] + itemResources
    }

    private func canvasResource(
        for moduleItemResponse: CanvasModuleItemResponse,
        parentTitle: String
    ) -> CanvasCourseResource? {
        guard let kind = CanvasCourseResourceKind(moduleItemType: moduleItemResponse.type) else {
            return nil
        }

        let id = moduleItemResponse.contentID?.isEmpty == false
            ? moduleItemResponse.contentID ?? moduleItemResponse.id
            : moduleItemResponse.id
        let sourceID = moduleItemResponse.id.isEmpty ? id : moduleItemResponse.id
        let htmlURLString = moduleItemResponse.htmlURLString
            ?? moduleItemResponse.externalURLString
            ?? moduleItemResponse.urlString
        return CanvasCourseResource(
            id: id,
            title: moduleItemResponse.title.isEmpty ? "\(kind.displayName) \(id)" : moduleItemResponse.title,
            kind: kind,
            htmlURLString: htmlURLString,
            parentTitle: parentTitle,
            mimeType: nil,
            sizeBytes: nil,
            lockedForUser: moduleItemResponse.contentDetails?.lockedForUser,
            updatedAt: nil,
            sourceResource: "canvas/modules/items/\(sourceID)"
        )
    }

    private func canvasResource(for pageResponse: CanvasPageResponse) -> CanvasCourseResource {
        let id = pageResponse.pageID?.isEmpty == false ? pageResponse.pageID ?? pageResponse.url : pageResponse.url
        return CanvasCourseResource(
            id: id,
            title: pageResponse.title.isEmpty ? "Canvas page \(id)" : pageResponse.title,
            kind: .page,
            htmlURLString: pageResponse.htmlURLString,
            parentTitle: "Course page",
            mimeType: nil,
            sizeBytes: nil,
            lockedForUser: pageResponse.published == false,
            updatedAt: pageResponse.updatedAt.flatMap(dateParser.date(from:)),
            sourceResource: "canvas/pages/\(pageResponse.url)"
        )
    }

    private func canvasResource(for fileResponse: CanvasFileResponse) -> CanvasCourseResource {
        CanvasCourseResource(
            id: fileResponse.id,
            title: fileResponse.displayName ?? fileResponse.filename ?? "Canvas file \(fileResponse.id)",
            kind: .file,
            htmlURLString: fileResponse.htmlURLString ?? fileResponse.urlString,
            parentTitle: fileResponse.folderID.map { "folder \($0)" },
            mimeType: fileResponse.contentType,
            sizeBytes: fileResponse.size,
            lockedForUser: fileResponse.lockedForUser,
            updatedAt: fileResponse.updatedAt.flatMap(dateParser.date(from:)),
            sourceResource: "canvas/files/\(fileResponse.id)"
        )
    }

    private func uniqueResources(_ resources: [CanvasCourseResource]) -> [CanvasCourseResource] {
        var seenKeys = Set<String>()
        var uniqueResources: [CanvasCourseResource] = []

        for resource in resources {
            let key = "\(resource.kind.rawValue):\(resource.id)"
            guard !seenKeys.contains(key) else { continue }
            seenKeys.insert(key)
            uniqueResources.append(resource)
        }

        return uniqueResources
    }

    private func discoveredCourse(
        for courseResponse: CanvasListedCourseResponse,
        baseURL: URL
    ) -> CanvasDiscoveredCourse {
        let enrollment = courseResponse.enrollments?.first(where: { enrollment in
            enrollment.type == "StudentEnrollment"
                || enrollment.hasVisibleGradeSignal
        })
        let baseURLString = normalizedBaseURLString(from: baseURL)
        let courseID = courseResponse.id.isEmpty ? UUID().uuidString : courseResponse.id
        return CanvasDiscoveredCourse(
            id: courseID,
            name: courseResponse.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                ? courseResponse.name ?? "Canvas course \(courseID)"
                : "Canvas course \(courseID)",
            courseCode: courseResponse.courseCode,
            workflowState: courseResponse.workflowState,
            baseURLString: baseURLString,
            currentGrade: enrollment?.currentGrade,
            currentScore: enrollment?.currentScore,
            finalGrade: enrollment?.finalGrade,
            finalScore: enrollment?.finalScore,
            htmlURLString: enrollment?.htmlURLString ?? "\(baseURLString)/courses/\(courseID)/grades",
            updatedAt: Date()
        )
    }

    private func normalizedBaseURLString(from baseURL: URL) -> String {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.path = ""
        components?.query = nil
        components?.fragment = nil
        return components?.url?.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? baseURL.absoluteString
    }
}

struct CourseCanvasTokenStore {
    private let serviceName = "ClickyCourseWorkspaces.Canvas"

    func saveAccessToken(_ accessToken: String, workspaceID: String) throws {
        let tokenData = Data(accessToken.utf8)
        let query = keychainQuery(workspaceID: workspaceID)

        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = tokenData
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw CourseCanvasSyncError.tokenStorageFailed(status)
        }
    }

    func accessToken(workspaceID: String) throws -> String? {
        var query = keychainQuery(workspaceID: workspaceID)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = true

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw CourseCanvasSyncError.tokenStorageFailed(status)
        }
        guard let tokenData = item as? Data else {
            return nil
        }
        return String(data: tokenData, encoding: .utf8)
    }

    func deleteAccessToken(workspaceID: String) throws {
        let status = SecItemDelete(keychainQuery(workspaceID: workspaceID) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw CourseCanvasSyncError.tokenStorageFailed(status)
        }
    }

    private func keychainQuery(workspaceID: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: workspaceID
        ]
    }
}

private struct CanvasCourseResponse: Decodable {
    let id: String
    let name: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleString(forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name)
    }
}

private struct CanvasListedCourseResponse: Decodable {
    let id: String
    let name: String?
    let courseCode: String?
    let workflowState: String?
    let enrollments: [CanvasCourseEnrollmentSummaryResponse]?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case courseCode = "course_code"
        case workflowState = "workflow_state"
        case enrollments
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleString(forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        courseCode = try container.decodeIfPresent(String.self, forKey: .courseCode)
        workflowState = try container.decodeIfPresent(String.self, forKey: .workflowState)
        enrollments = try container.decodeIfPresent([CanvasCourseEnrollmentSummaryResponse].self, forKey: .enrollments)
    }
}

private struct CanvasCourseEnrollmentSummaryResponse: Decodable {
    let type: String?
    let currentScore: Double?
    let finalScore: Double?
    let currentGrade: String?
    let finalGrade: String?
    let htmlURLString: String?
    let grades: CanvasEnrollmentGradesResponse?

    var hasVisibleGradeSignal: Bool {
        currentScore != nil
            || finalScore != nil
            || currentGrade?.isEmpty == false
            || finalGrade?.isEmpty == false
            || grades?.hasVisibleGradeSignal == true
    }

    enum CodingKeys: String, CodingKey {
        case type
        case currentScore = "computed_current_score"
        case finalScore = "computed_final_score"
        case currentGrade = "computed_current_grade"
        case finalGrade = "computed_final_grade"
        case htmlURLString = "html_url"
        case grades
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        grades = try container.decodeIfPresent(CanvasEnrollmentGradesResponse.self, forKey: .grades)
        currentScore = try container.decodeFlexibleDoubleIfPresent(forKey: .currentScore) ?? grades?.currentScore
        finalScore = try container.decodeFlexibleDoubleIfPresent(forKey: .finalScore) ?? grades?.finalScore
        currentGrade = try container.decodeIfPresent(String.self, forKey: .currentGrade) ?? grades?.currentGrade
        finalGrade = try container.decodeIfPresent(String.self, forKey: .finalGrade) ?? grades?.finalGrade
        htmlURLString = try container.decodeIfPresent(String.self, forKey: .htmlURLString) ?? grades?.htmlURLString
    }
}

private struct CanvasAssignmentResponse: Decodable {
    let id: String
    let name: String
    let dueAt: String?
    let pointsPossible: Double?
    let htmlURLString: String?
    let lockedForUser: Bool?
    let isQuizAssignment: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case dueAt = "due_at"
        case pointsPossible = "points_possible"
        case htmlURLString = "html_url"
        case lockedForUser = "locked_for_user"
        case isQuizAssignment = "is_quiz_assignment"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleString(forKey: .id)
        name = (try? container.decode(String.self, forKey: .name)) ?? "Canvas assignment"
        dueAt = try container.decodeIfPresent(String.self, forKey: .dueAt)
        pointsPossible = try container.decodeIfPresent(Double.self, forKey: .pointsPossible)
        htmlURLString = try container.decodeIfPresent(String.self, forKey: .htmlURLString)
        lockedForUser = try container.decodeIfPresent(Bool.self, forKey: .lockedForUser)
        isQuizAssignment = try container.decodeIfPresent(Bool.self, forKey: .isQuizAssignment)
    }
}

private struct CanvasModuleResponse: Decodable {
    let id: String
    let name: String
    let state: String?
    let items: [CanvasModuleItemResponse]?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case state
        case items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleString(forKey: .id)
        name = (try? container.decode(String.self, forKey: .name)) ?? "Canvas module"
        state = try container.decodeIfPresent(String.self, forKey: .state)
        items = try container.decodeIfPresent([CanvasModuleItemResponse].self, forKey: .items)
    }
}

private struct CanvasModuleItemResponse: Decodable {
    let id: String
    let title: String
    let type: String?
    let contentID: String?
    let htmlURLString: String?
    let urlString: String?
    let externalURLString: String?
    let contentDetails: CanvasModuleItemContentDetailsResponse?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case type
        case contentID = "content_id"
        case htmlURLString = "html_url"
        case urlString = "url"
        case externalURLString = "external_url"
        case contentDetails = "content_details"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleString(forKey: .id)
        title = (try? container.decode(String.self, forKey: .title)) ?? "Canvas item"
        type = try container.decodeIfPresent(String.self, forKey: .type)
        contentID = try container.decodeFlexibleStringIfPresent(forKey: .contentID)
        htmlURLString = try container.decodeIfPresent(String.self, forKey: .htmlURLString)
        urlString = try container.decodeIfPresent(String.self, forKey: .urlString)
        externalURLString = try container.decodeIfPresent(String.self, forKey: .externalURLString)
        contentDetails = try container.decodeIfPresent(CanvasModuleItemContentDetailsResponse.self, forKey: .contentDetails)
    }
}

private struct CanvasModuleItemContentDetailsResponse: Decodable {
    let lockedForUser: Bool?

    enum CodingKeys: String, CodingKey {
        case lockedForUser = "locked_for_user"
    }
}

private struct CanvasPageResponse: Decodable {
    let pageID: String?
    let url: String
    let title: String
    let htmlURLString: String?
    let updatedAt: String?
    let published: Bool?

    enum CodingKeys: String, CodingKey {
        case pageID = "page_id"
        case url
        case title
        case htmlURLString = "html_url"
        case updatedAt = "updated_at"
        case published
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pageID = try container.decodeFlexibleStringIfPresent(forKey: .pageID)
        url = (try? container.decode(String.self, forKey: .url)) ?? pageID ?? UUID().uuidString
        title = (try? container.decode(String.self, forKey: .title)) ?? "Canvas page"
        htmlURLString = try container.decodeIfPresent(String.self, forKey: .htmlURLString)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        published = try container.decodeIfPresent(Bool.self, forKey: .published)
    }
}

private struct CanvasFileResponse: Decodable {
    let id: String
    let displayName: String?
    let filename: String?
    let contentType: String?
    let size: Int64?
    let urlString: String?
    let htmlURLString: String?
    let folderID: String?
    let lockedForUser: Bool?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case filename
        case contentType = "content-type"
        case size
        case urlString = "url"
        case htmlURLString = "html_url"
        case folderID = "folder_id"
        case lockedForUser = "locked_for_user"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleString(forKey: .id)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        filename = try container.decodeIfPresent(String.self, forKey: .filename)
        contentType = try container.decodeIfPresent(String.self, forKey: .contentType)
        size = try container.decodeFlexibleInt64IfPresent(forKey: .size)
        urlString = try container.decodeIfPresent(String.self, forKey: .urlString)
        htmlURLString = try container.decodeIfPresent(String.self, forKey: .htmlURLString)
        folderID = try container.decodeFlexibleStringIfPresent(forKey: .folderID)
        lockedForUser = try container.decodeIfPresent(Bool.self, forKey: .lockedForUser)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

private struct CanvasEnrollmentResponse: Decodable {
    let id: String
    let type: String?
    let grades: CanvasEnrollmentGradesResponse?

    enum CodingKeys: String, CodingKey {
        case id
        case type
        case grades
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleString(forKey: .id)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        grades = try container.decodeIfPresent(CanvasEnrollmentGradesResponse.self, forKey: .grades)
    }
}

private struct CanvasEnrollmentGradesResponse: Decodable {
    let htmlURLString: String?
    let currentGrade: String?
    let finalGrade: String?
    let currentScore: Double?
    let finalScore: Double?

    var hasVisibleGradeSignal: Bool {
        currentGrade?.isEmpty == false
            || finalGrade?.isEmpty == false
            || currentScore != nil
            || finalScore != nil
    }

    enum CodingKeys: String, CodingKey {
        case htmlURLString = "html_url"
        case currentGrade = "current_grade"
        case finalGrade = "final_grade"
        case currentScore = "current_score"
        case finalScore = "final_score"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        htmlURLString = try container.decodeIfPresent(String.self, forKey: .htmlURLString)
        currentGrade = try container.decodeIfPresent(String.self, forKey: .currentGrade)
        finalGrade = try container.decodeIfPresent(String.self, forKey: .finalGrade)
        currentScore = try container.decodeFlexibleDoubleIfPresent(forKey: .currentScore)
        finalScore = try container.decodeFlexibleDoubleIfPresent(forKey: .finalScore)
    }
}

private struct CanvasDateParser {
    private let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private let fallbackISO8601Formatter = ISO8601DateFormatter()

    func date(from text: String) -> Date? {
        iso8601Formatter.date(from: text) ?? fallbackISO8601Formatter.date(from: text)
    }
}

private extension KeyedDecodingContainer {
    func decodeFlexibleStringIfPresent(forKey key: Key) throws -> String? {
        if let stringValue = try? decodeIfPresent(String.self, forKey: key) {
            return stringValue
        }
        if let integerValue = try? decodeIfPresent(Int.self, forKey: key) {
            return String(integerValue)
        }
        if let doubleValue = try? decodeIfPresent(Double.self, forKey: key) {
            return String(Int(doubleValue))
        }
        return nil
    }

    func decodeFlexibleString(forKey key: Key) throws -> String {
        if let stringValue = try? decode(String.self, forKey: key) {
            return stringValue
        }
        if let integerValue = try? decode(Int.self, forKey: key) {
            return String(integerValue)
        }
        if let doubleValue = try? decode(Double.self, forKey: key) {
            return String(Int(doubleValue))
        }
        return ""
    }

    func decodeFlexibleDoubleIfPresent(forKey key: Key) throws -> Double? {
        if let doubleValue = try? decodeIfPresent(Double.self, forKey: key) {
            return doubleValue
        }
        if let intValue = try? decodeIfPresent(Int.self, forKey: key) {
            return Double(intValue)
        }
        if let stringValue = try? decodeIfPresent(String.self, forKey: key) {
            return Double(stringValue)
        }
        return nil
    }

    func decodeFlexibleInt64IfPresent(forKey key: Key) throws -> Int64? {
        if let int64Value = try? decodeIfPresent(Int64.self, forKey: key) {
            return int64Value
        }
        if let intValue = try? decodeIfPresent(Int.self, forKey: key) {
            return Int64(intValue)
        }
        if let doubleValue = try? decodeIfPresent(Double.self, forKey: key) {
            return Int64(doubleValue)
        }
        if let stringValue = try? decodeIfPresent(String.self, forKey: key) {
            return Int64(stringValue)
        }
        return nil
    }
}

private extension CanvasCourseResourceKind {
    init?(moduleItemType: String?) {
        switch moduleItemType?.lowercased() {
        case "file":
            self = .file
        case "page", "wiki_page":
            self = .page
        default:
            return nil
        }
    }

    var sortRank: Int {
        switch self {
        case .module:
            return 0
        case .page:
            return 1
        case .file:
            return 2
        }
    }
}
