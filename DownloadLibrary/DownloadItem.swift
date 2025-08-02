////
////  DownloadItem.swift
////  DownloadLibrary
////
////  Created by Sharad Shakya on 28/07/25.
////
//
//import Foundation
//import SwiftUICore
//
//
//class DownloadItem: ObservableObject, Identifiable {
//    let id = UUID()
//    let fileName: String
//    let sourceURL: URL
//    
//    @Published var progress: Double = 0.0
//    @Published var status: DownloadTaskStatus = .pending
//    @Published var localURL: URL?
//    @Published var errorMessage: String?
//    
//    private var downloadTask: DownloadTask?
//    
//    init(fileName: String, sourceURL: URL) {
//        self.fileName = fileName
//        self.sourceURL = sourceURL
//    }
//    
//    func setDownloadTask(_ task: DownloadTask) {
//        self.downloadTask = task
//        
//        // Add callback to update UI
//        task.addDownloadCallback(callback: DownloadItemCallback(downloadItem: self))
//    }
//    
//    func pause() {
//        downloadTask?.pause()
//    }
//    
//    func resume() {
//        downloadTask?.resume()
//    }
//    
//    func cancel() {
//        downloadTask?.cancel()
//    }
//    
//    var canPause: Bool {
//        status == .downloading
//    }
//    
//    var canResume: Bool {
//        status == .paused
//    }
//    
//    var canCancel: Bool {
//        status == .downloading || status == .paused || status == .pending
//    }
//    
//    var statusText: String {
//        switch status {
//        case .pending:
//            return "Pending"
//        case .downloading:
//            return "Downloading"
//        case .paused:
//            return "Paused"
//        case .completed:
//            return "Completed"
//        case .failed(let error):
//            return "Failed: \(error.localizedDescription)"
//        case .cancelled:
//            return "Cancelled"
//        }
//    }
//    
//    var statusColor: Color {
//        switch status {
//        case .pending:
//            return .orange
//        case .downloading:
//            return .blue
//        case .paused:
//            return .yellow
//        case .completed:
//            return .green
//        case .failed:
//            return .red
//        case .cancelled:
//            return .gray
//        }
//    }
//}
//
//// MARK: - Download Item Callback
//
//public protocol FileDownloadCallBack: AnyObject, Sendable {
//    func onProgress(_ progress: Double)           // 0.0 to 1.0
//    func onStatusChanged(_ status: DownloadTaskStatus)
//    func onCompleted(_ localURL: URL)            // Final file location
//    func onFailed(_ error: Error)                // Detailed error info
//}
//
//private class DownloadItemCallback: FileDownloadCallBack {
//    private weak var downloadItem: DownloadItem?
//    
//    init(downloadItem: DownloadItem) {
//        self.downloadItem = downloadItem
//    }
//    
//    func onProgress(_ progress: Double) {
//        DispatchQueue.main.async {
//            self.downloadItem?.progress = progress
//        }
//    }
//    
//    func onStatusChanged(_ status: DownloadTaskStatus) {
//        DispatchQueue.main.async {
//            self.downloadItem?.status = status
//        }
//    }
//    
//    func onCompleted(_ localURL: URL) {
//        DispatchQueue.main.async {
//            self.downloadItem?.localURL = localURL
//        }
//    }
//    
//    func onFailed(_ error: Error) {
//        DispatchQueue.main.async {
//            self.downloadItem?.errorMessage = error.localizedDescription
//        }
//    }
//}
//
//
//public enum DownloadTaskStatus: Equatable, Sendable {
//    case pending    // Task created but not started
//    case downloading // Actively downloading
//    case paused     // Temporarily suspended
//    case completed  // Successfully finished
//    case failed(Error) // Failed with specific error
//    case cancelled  // User or system cancelled
//    
//    // Custom equality comparison - especially important for .failed cases
//    // Scenario: Two failed downloads with same error should be considered equal
//    public static func == (lhs: DownloadTaskStatus, rhs: DownloadTaskStatus) -> Bool {
//        switch (lhs, rhs) {
//        case (.pending, .pending),
//             (.downloading, .downloading),
//             (.paused, .paused),
//             (.completed, .completed),
//             (.cancelled, .cancelled):
//            return true
//        case (.failed(let lhsError), .failed(let rhsError)):
//            // Compare error descriptions since Error protocol doesn't conform to Equatable
//            return lhsError.localizedDescription == rhsError.localizedDescription
//        default:
//            return false
//        }
//    }
//}
//
//public final class DownloadTask: @unchecked Sendable {
//    // Thread-safe property access with dedicated locks
//    private let statusLock = NSLock()
//    private var _status: DownloadTaskStatus = .pending
//    public private(set) var status: DownloadTaskStatus {
//        get {
//            statusLock.lock()
//            defer { statusLock.unlock() }
//            return _status
//        }
//        set {
//            statusLock.lock()
//            defer { statusLock.unlock() }
//            _status = newValue
//        }
//    }
//    
//    private let progressLock = NSLock()
//    private var _progress: Double = 0.0
//    public private(set) var progress: Double {
//        get {
//            progressLock.lock()
//            defer { progressLock.unlock() }
//            return _progress
//        }
//        set {
//            progressLock.lock()
//            defer { progressLock.unlock() }
//            _progress = newValue
//        }
//    }
//    
//    public let id: UUID
//    internal let job: DownloadJob
//    
//    init(id: UUID, job: DownloadJob) {
//        self.id = id
//        self.job = job
//        
//        // Sync initial state from job
//        updateFromJob()
//    }
//    
//    // Public API methods delegate to internal job
//    public func addDownloadCallback(callback: FileDownloadCallBack) {
//        job.register(callBack: callback)
//    }
//    
//    public func pause() {
//        job.pause()
//        updateFromJob()
//    }
//    
//    public func resume() {
//        job.resume()
//        updateFromJob()
//    }
//    
//    public func cancel() {
//        job.cancel()
//        updateFromJob()
//    }
//    
//    // Internal methods for state synchronization
//    internal func update(status: DownloadTaskStatus) {
//        statusLock.lock()
//        defer { statusLock.unlock() }
//        _status = status
//    }
//    
//    internal func update(progress: Double) {
//        progressLock.lock()
//        defer { progressLock.unlock() }
//        _progress = progress
//    }
//    
//    private func updateFromJob() {
//        statusLock.lock()
//        _status = job.status
//        statusLock.unlock()
//        
//        progressLock.lock()
//        _progress = job.progress
//        progressLock.unlock()
//    }
//}
//
//internal protocol DownloadJob: AnyObject {
//    var status: DownloadTaskStatus { get }
//    var progress: Double { get }
//    
//    func start()   // Begin download
//    func pause()   // Suspend download (resumable)
//    func resume()  // Continue paused download
//    func cancel()  // Permanently stop download
//    func register(callBack: FileDownloadCallBack) // Add observer
//}
//
//
//public struct DownloadRequest {
//    public let source: URL        // Remote file URL
//    public let destination: String // Local file path
//    
//    public init(source: URL, destination: String) {
//        self.source = source
//        self.destination = destination
//    }
//}
//
//public struct FileDownloadConfig {
//    public let maxParallelDownloads: Int      // Default: 5 concurrent downloads
//    public let customHeaders: [String: String] // HTTP headers for all requests
//    
//    public init(maxParallelDownloads: Int = 5, customHeaders: [String : String] = [:]) {
//        self.maxParallelDownloads = maxParallelDownloads
//        self.customHeaders = customHeaders
//    }
//}
//
//public struct FileDownloaderFactory {
//    public static func createDownloader(config: FileDownloadConfig = FileDownloadConfig()) -> FileDownloader {
//        return DefaultDownloader(config: config)
//    }
//}
//
//
//public protocol FileDownloader {
//    func download(_ request: DownloadRequest) -> DownloadTask
//    func pauseAll()    // Pause all active downloads
//    func resumeAll()   // Resume all paused downloads
//    func cancelAll()   // Cancel and cleanup all downloads
//    func listAll() -> [DownloadTask] // Get all download tasks
//}
//
//
//internal final class DefaultDownloader: NSObject, FileDownloader, @unchecked Sendable {
//    private let config: FileDownloadConfig
//    private let session: URLSession
//    
//    // THREAD SAFETY: Multiple locks for different data structures
//    private let tasksLock = NSLock()              // Protects downloadTasks dictionary
//    private let activeDownloadsLock = NSLock()    // Protects activeDownloads counter
//    private let pendingTasksLock = NSLock()       // Protects pendingTasks queue
//    
//    // All download tasks (active + completed + failed)
//    private var _downloadTasks: [UUID: DownloadTask] = [:]
//    private var downloadTasks: [UUID: DownloadTask] {
//        get {
//            tasksLock.lock()
//            defer { tasksLock.unlock() }
//            return _downloadTasks
//        }
//        set {
//            tasksLock.lock()
//            defer { tasksLock.unlock() }
//            _downloadTasks = newValue
//        }
//    }
//    
//    // CONCURRENT QUEUE: Handles multiple download management operations
//    private let queue = DispatchQueue(label: "downloader.queue", attributes: .concurrent)
//    
//    // Current number of active downloads (vs maxParallelDownloads limit)
//    private var _activeDownloads = 0
//    private var activeDownloads: Int {
//        get {
//            activeDownloadsLock.lock()
//            defer { activeDownloadsLock.unlock() }
//            return _activeDownloads
//        }
//        set {
//            activeDownloadsLock.lock()
//            defer { activeDownloadsLock.unlock() }
//            _activeDownloads = newValue
//        }
//    }
//    
//    // Queue of downloads waiting for available slots
//    private var _pendingTasks: [DownloadTask] = []
//    private var pendingTasks: [DownloadTask] {
//        get {
//            pendingTasksLock.lock()
//            defer { pendingTasksLock.unlock() }
//            return _pendingTasks
//        }
//        set {
//            pendingTasksLock.lock()
//            defer { pendingTasksLock.unlock() }
//            _pendingTasks = newValue
//        }
//    }
//    
//    init(config: FileDownloadConfig) {
//        self.config = config
//        
//        // Configure URLSession for parallel downloads
//        let sessionConfig = URLSessionConfiguration.default
//        // CRITICAL: Limits concurrent connections per host to prevent server overload
//        sessionConfig.httpMaximumConnectionsPerHost = config.maxParallelDownloads
//        
//        self.session = URLSession(configuration: sessionConfig)
//        super.init()
//        
//        // Background priority for download operations
//        self.session.delegateQueue.qualityOfService = .utility
//    }
//    
//    /**
//     * Main download method: Creates and queues download task
//     *
//     * PARALLEL DOWNLOAD LOGIC:
//     * 1. Create DownloadTask with unique ID
//     * 2. Register internal callback for state management
//     * 3. Start immediately if under parallel limit
//     * 4. Queue for later if at parallel limit
//     */
//    func download(_ request: DownloadRequest) -> DownloadTask {
//        let taskId = UUID()
//        let job = URLSessionDownloadJob(request: request, config: config, session: session)
//        let downloadTask = DownloadTask(id: taskId, job: job)
//        
//        // Register internal callback to track download lifecycle
//        let internalCallback = InternalDownloadCallback(downloader: self, taskId: taskId)
//        job.register(callBack: internalCallback)
//        
//        // Use async to avoid blocking caller
//        queue.async { [weak self, taskId] in
//            guard let self = self else { return }
//            
//            // Store task for management
//            self.tasksLock.lock()
//            self._downloadTasks[taskId] = downloadTask
//            self.tasksLock.unlock()
//            
//            // PARALLEL LIMIT CHECK: Start immediately or queue
//            if self.activeDownloads < self.config.maxParallelDownloads {
//                self.startDownload(downloadTask)
//            } else {
//                // Add to pending queue - will start when slot becomes available
//                self.pendingTasksLock.lock()
//                self._pendingTasks.append(downloadTask)
//                self.pendingTasksLock.unlock()
//            }
//        }
//        
//        return downloadTask
//    }
//    
//    /**
//     * Pause all downloads: Useful for network conservation
//     * SCENARIO: User goes into airplane mode or low battery
//     */
//    func pauseAll() {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            let tasks = self.downloadTasks
//            for task in tasks.values {
//                task.pause()
//            }
//        }
//    }
//    
//    /**
//     * Resume all paused downloads: Respecting parallel limits
//     * SCENARIO: Network connectivity restored
//     */
//    func resumeAll() {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            let tasks = self.downloadTasks
//            for task in tasks.values {
//                if task.status == .paused {
//                    task.resume()
//                }
//            }
//        }
//    }
//    
//    /**
//     * Cancel all downloads: Complete cleanup
//     * SCENARIO: App termination or reset functionality
//     */
//    func cancelAll() {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            let tasks = self.downloadTasks
//            for task in tasks.values {
//                task.cancel()
//            }
//            
//            // Complete cleanup
//            self.tasksLock.lock()
//            self._downloadTasks.removeAll()
//            self.tasksLock.unlock()
//            
//            self.pendingTasksLock.lock()
//            self._pendingTasks.removeAll()
//            self.pendingTasksLock.unlock()
//            
//            self.activeDownloads = 0
//        }
//    }
//    
//    /**
//     * List all downloads: Thread-safe snapshot
//     * SCENARIO: UI display of download status
//     */
//    func listAll() -> [DownloadTask] {
//        return queue.sync { [weak self] in
//            guard let self = self else { return [] }
//            return Array(self.downloadTasks.values)
//        }
//    }
//    
//    /**
//     * Start individual download: Increment active counter
//     */
//    private func startDownload(_ downloadTask: DownloadTask) {
//        downloadTask.job.start()
//        activeDownloadsLock.lock()
//        _activeDownloads += 1
//        activeDownloadsLock.unlock()
//    }
//    
//    // DOWNLOAD LIFECYCLE CALLBACKS: Called by InternalDownloadCallback
//    
//    internal func downloadCompleted(taskId: UUID) {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            self.activeDownloadsLock.lock()
//            self._activeDownloads -= 1
//            self.activeDownloadsLock.unlock()
//            // Free up slot for next pending download
//            self.startNextPendingDownload()
//        }
//    }
//    
//    internal func downloadFailed(taskId: UUID) {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            self.activeDownloadsLock.lock()
//            self._activeDownloads -= 1
//            self.activeDownloadsLock.unlock()
//            // Free up slot for next pending download
//            self.startNextPendingDownload()
//        }
//    }
//    
//    internal func downloadCancelled(taskId: UUID) {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            // Remove cancelled task from tracking
//            self.tasksLock.lock()
//            self._downloadTasks.removeValue(forKey: taskId)
//            self.tasksLock.unlock()
//            
//            self.activeDownloadsLock.lock()
//            self._activeDownloads -= 1
//            self.activeDownloadsLock.unlock()
//            
//            // Free up slot for next pending download
//            self.startNextPendingDownload()
//        }
//    }
//    
//    // State synchronization methods
//    internal func updateTaskProgress(taskId: UUID, progress: Double) {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            self.tasksLock.lock()
//            self._downloadTasks[taskId]?.update(progress: progress)
//            self.tasksLock.unlock()
//        }
//    }
//    
//    internal func updateTaskStatus(taskId: UUID, status: DownloadTaskStatus) {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            self.tasksLock.lock()
//            self._downloadTasks[taskId]?.update(status: status)
//            self.tasksLock.unlock()
//        }
//    }
//    
//    /**
//     * CRITICAL METHOD: Manages parallel download queue
//     *
//     * PARALLEL DOWNLOAD SCENARIOS:
//     * 1. Download completes -> start next pending
//     * 2. Download fails -> start next pending
//     * 3. Download cancelled -> start next pending
//     * 4. No pending downloads -> wait for new requests
//     * 5. Still at parallel limit -> wait for more completions
//     */
//    private func startNextPendingDownload() {
//        // Check if we have capacity for more downloads
//        guard activeDownloads < config.maxParallelDownloads else { return }
//        
//        // Get next pending download
//        pendingTasksLock.lock()
//        guard !_pendingTasks.isEmpty else {
//            pendingTasksLock.unlock()
//            return
//        }
//        let nextTask = _pendingTasks.removeFirst()
//        pendingTasksLock.unlock()
//        
//        // Start the next download
//        startDownload(nextTask)
//    }
//}
//
//private final class InternalDownloadCallback: FileDownloadCallBack, @unchecked Sendable {
//    private weak var downloader: DefaultDownloader?
//    private let taskId: UUID
//    
//    init(downloader: DefaultDownloader, taskId: UUID) {
//        self.downloader = downloader
//        self.taskId = taskId
//    }
//    
//    func onProgress(_ progress: Double) {
//        downloader?.updateTaskProgress(taskId: taskId, progress: progress)
//    }
//    
//    func onStatusChanged(_ status: DownloadTaskStatus) {
//        downloader?.updateTaskStatus(taskId: taskId, status: status)
//        
//        // CRITICAL: Status changes affect parallel download queue management
//        switch status {
//        case .completed:
//            downloader?.downloadCompleted(taskId: taskId)
//        case .failed:
//            downloader?.downloadFailed(taskId: taskId)
//        case .cancelled:
//            downloader?.downloadCancelled(taskId: taskId)
//        default:
//            break // .pending, .downloading, .paused don't affect queue
//        }
//    }
//    
//    func onCompleted(_ localURL: URL) {
//        // Additional completion handling if needed in future
//    }
//    
//    func onFailed(_ error: Error) {
//        // Additional failure handling if needed in future
//    }
//}
//
//
//internal final class URLSessionDownloadJob: NSObject, DownloadJob, @unchecked Sendable {
//    private let request: DownloadRequest
//    private let config: FileDownloadConfig
//    private let session: URLSession
//    
//    // THREAD SAFETY: Separate locks for different concerns to reduce contention
//    private let downloadTaskLock = NSLock()  // Protects URLSessionDownloadTask
//    private let statusLock = NSLock()        // Protects status changes
//    private let progressLock = NSLock()      // Protects progress updates
//    
//    // Thread-safe URLSessionDownloadTask access
//    private var _downloadTask: URLSessionDownloadTask?
//    private var downloadTask: URLSessionDownloadTask? {
//        get {
//            downloadTaskLock.lock()
//            defer { downloadTaskLock.unlock() }
//            return _downloadTask
//        }
//        set {
//            downloadTaskLock.lock()
//            defer { downloadTaskLock.unlock() }
//            _downloadTask = newValue
//        }
//    }
//    
//    private var callbacks: [FileDownloadCallBack] = []
//    // CONCURRENT QUEUE: Allows multiple callback notifications simultaneously
//    // Only callback registration uses barrier flag for thread safety
//    private let queue = DispatchQueue(label: "download.job.queue", attributes: .concurrent)
//    
//    // Thread-safe status management with change notification
//    private var _status: DownloadTaskStatus = .pending
//    private(set) var status: DownloadTaskStatus {
//        get {
//            statusLock.lock()
//            defer { statusLock.unlock() }
//            return _status
//        }
//        set {
//            statusLock.lock()
//            let oldValue = _status
//            _status = newValue
//            statusLock.unlock()
//            
//            // Only notify if status actually changed (prevents duplicate notifications)
//            if oldValue != newValue {
//                notifyStatusChanged()
//            }
//        }
//    }
//    
//    // Thread-safe progress management with change notification
//    private var _progress: Double = 0.0
//    private(set) var progress: Double {
//        get {
//            progressLock.lock()
//            defer { progressLock.unlock() }
//            return _progress
//        }
//        set {
//            progressLock.lock()
//            let oldValue = _progress
//            _progress = newValue
//            progressLock.unlock()
//            
//            // Only notify if progress actually changed
//            if oldValue != newValue {
//                notifyProgress()
//            }
//        }
//    }
//    
//    init(request: DownloadRequest, config: FileDownloadConfig, session: URLSession) {
//        self.request = request
//        self.config = config
//        self.session = session
//        super.init()
//    }
//    
//    /**
//     * Start download: Creates URLSessionDownloadTask and begins transfer
//     * SCENARIO: Only starts if pending or paused to prevent duplicate downloads
//     */
//    func start() {
//        guard status == .pending || status == .paused else { return }
//        
//        var urlRequest = URLRequest(url: request.source)
//        
//        // Apply custom headers (authentication, user-agent, etc.)
//        for (key, value) in config.customHeaders {
//            urlRequest.setValue(value, forHTTPHeaderField: key)
//        }
//        
//        downloadTask = session.downloadTask(with: urlRequest)
//        downloadTask?.resume()
//        status = .downloading
//    }
//    
//    /**
//     * Pause download: Suspends URLSessionDownloadTask
//     * SCENARIO: Network optimization during low battery or background mode
//     */
//    func pause() {
//        guard status == .downloading else { return }
//        downloadTask?.suspend()
//        status = .paused
//    }
//    
//    /**
//     * Resume download: Continues from where it was paused
//     * SCENARIO: Network becomes available or user manually resumes
//     */
//    func resume() {
//        guard status == .paused else { return }
//        downloadTask?.resume()
//        status = .downloading
//    }
//    
//    /**
//     * Cancel download: Permanently stops and cleans up
//     * SCENARIO: User cancellation or app cleanup
//     */
//    func cancel() {
//        downloadTask?.cancel()
//        status = .cancelled
//    }
//    
//    /**
//     * Register callback: Thread-safe addition of observers
//     * BARRIER FLAG: Ensures exclusive write access when modifying callbacks array
//     */
//    func register(callBack: FileDownloadCallBack) {
//        queue.async(flags: .barrier) { [weak self] in
//            guard let self = self else { return }
//            self.callbacks.append(callBack)
//        }
//    }
//    
//    // NOTIFICATION METHODS: All callbacks executed on main queue for UI updates
//    
//    private func notifyProgress() {
//        let currentProgress = progress
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            for callback in self.callbacks {
//                DispatchQueue.main.async {
//                    callback.onProgress(currentProgress)
//                }
//            }
//        }
//    }
//    
//    private func notifyStatusChanged() {
//        let currentStatus = status
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            for callback in self.callbacks {
//                DispatchQueue.main.async {
//                    callback.onStatusChanged(currentStatus)
//                }
//            }
//        }
//    }
//    
//    private func notifyCompleted(url: URL) {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            for callback in self.callbacks {
//                DispatchQueue.main.async {
//                    callback.onCompleted(url)
//                }
//            }
//        }
//    }
//    
//    private func notifyFailed(error: Error) {
//        queue.async { [weak self] in
//            guard let self = self else { return }
//            for callback in self.callbacks {
//                DispatchQueue.main.async {
//                    callback.onFailed(error)
//                }
//            }
//        }
//    }
//}
//
//// MARK: - URLSessionDownloadDelegate Implementation
///**
// * URLSessionDownloadDelegate: Handles URLSession download events
// * These methods are called by URLSession on its delegate queue
// */
//extension URLSessionDownloadJob: URLSessionDownloadDelegate {
//    
//    /**
//     * Download completion handler
//     * CRITICAL SCENARIOS:
//     * 1. Directory creation failure
//     * 2. File already exists at destination
//     * 3. Insufficient disk space
//     * 4. Permission issues
//     */
//    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
//        do {
//            let destinationURL = URL(fileURLWithPath: request.destination)
//            
//            // Create directory structure if needed
//            // SCENARIO: Deep nested paths that don't exist yet
//            let directory = destinationURL.deletingLastPathComponent()
//            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
//            
//            // Remove existing file to prevent conflicts
//            // SCENARIO: Re-downloading same file or resuming incomplete download
//            if FileManager.default.fileExists(atPath: destinationURL.path) {
//                try FileManager.default.removeItem(at: destinationURL)
//            }
//            
//            // Move from temporary location to final destination
//            // SCENARIO: Atomic file operation to prevent corruption
//            try FileManager.default.moveItem(at: location, to: destinationURL)
//            
//            status = .completed
//            notifyCompleted(url: destinationURL)
//        } catch {
//            // FILE SYSTEM ERRORS: Disk full, permissions, path issues
//            status = .failed(error)
//            notifyFailed(error: error)
//        }
//    }
//    
//    /**
//     * Progress tracking during download
//     * SCENARIO: Real-time UI updates, bandwidth monitoring
//     */
//    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
//        guard totalBytesExpectedToWrite > 0 else { return }
//        let newProgress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
//        progress = newProgress
//    }
//    
//    /**
//     * Download completion (success or failure)
//     * SCENARIOS:
//     * 1. Network timeout
//     * 2. Server errors (404, 500, etc.)
//     * 3. User cancellation
//     * 4. Connection lost
//     */
//    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
//        if let error = error {
//            // Distinguish between cancellation and actual errors
//            if (error as NSError).code == NSURLErrorCancelled {
//                status = .cancelled
//            } else {
//                status = .failed(error)
//                notifyFailed(error: error)
//            }
//        }
//    }
//}
