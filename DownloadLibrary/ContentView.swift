//
//  ContentView.swift
//  DownloadLibrary
//
//  Created by Sharad Shakya on 28/07/25.
//

import SwiftUI


public enum DownloadTaskStatus: Equatable, Sendable {
    case pending
    case downloading
    case paused
    case completed
    case failed(Error)
    case cancelled
    
    public static func == (lhs: DownloadTaskStatus, rhs: DownloadTaskStatus) -> Bool {
        switch (lhs, rhs) {
        case (.pending, .pending),
             (.downloading, .downloading),
             (.paused, .paused),
             (.completed, .completed),
             (.cancelled, .cancelled):
            return true
        case (.failed(let lhsError), .failed(let rhsError)):
            return lhsError.localizedDescription == rhsError.localizedDescription
        default:
            return false
        }
    }
}

public protocol FileDownloadCallBack: AnyObject, Sendable {
    func onProgress(_ progress: Double)
    func onStatusChanged(_ status: DownloadTaskStatus)
    func onCompleted(_ localURL: URL)
    func onFailed(_ error: Error)
}

public protocol FileDownloader {
    func download(_ request: DownloadRequest) -> DownloadTask
    func pauseAll()
    func resumeAll()
    func cancelAll()
    func listAll() -> [DownloadTask]
}

public struct DownloadRequest {
    public let source: URL
    public let destination: String
    
    public init(source: URL, destination: String) {
        self.source = source
        self.destination = destination
    }
}

public struct FileDownloadConfig {
    public let maxParallelDownloads: Int
    public let customHeaders: [String: String]
    
    public init(maxParallelDownloads: Int = 5, customHeaders: [String : String] = [:]) {
        self.maxParallelDownloads = maxParallelDownloads
        self.customHeaders = customHeaders
    }
}

internal protocol DownloadJob: AnyObject {
    var status: DownloadTaskStatus { get }
    var progress: Double { get }
    
    func start()
    func pause()
    func resume()
    func cancel()
    func register(callBack: FileDownloadCallBack)
}

internal final class URLSessionDownloadJob: NSObject, DownloadJob, @unchecked Sendable {
    private let request: DownloadRequest
    private let config: FileDownloadConfig
    private let session: URLSession
    private let downloadTaskLock = NSLock()
    private var _downloadTask: URLSessionDownloadTask?
    private var downloadTask: URLSessionDownloadTask? {
        get {
            downloadTaskLock.lock()
            defer { downloadTaskLock.unlock() }
            return _downloadTask
        }
        set {
            downloadTaskLock.lock()
            defer { downloadTaskLock.unlock() }
            _downloadTask = newValue
        }
    }
    private var callbacks: [FileDownloadCallBack] = []
    private let queue = DispatchQueue(label: "download.job.queue", attributes: .concurrent)
    private let statusLock = NSLock()
    private let progressLock = NSLock()
    
    private var _status: DownloadTaskStatus = .pending
    private(set) var status: DownloadTaskStatus {
        get {
            statusLock.lock()
            defer { statusLock.unlock() }
            return _status
        }
        set {
            statusLock.lock()
            let oldValue = _status
            _status = newValue
            statusLock.unlock()
            
            if oldValue != newValue {
                notifyStatusChanged()
            }
        }
    }
    
    private var _progress: Double = 0.0
    private(set) var progress: Double {
        get {
            progressLock.lock()
            defer { progressLock.unlock() }
            return _progress
        }
        set {
            progressLock.lock()
            let oldValue = _progress
            _progress = newValue
            progressLock.unlock()
            
            if oldValue != newValue {
                notifyProgress()
            }
        }
    }
    
    init(request: DownloadRequest, config: FileDownloadConfig, session: URLSession) {
        self.request = request
        self.config = config
        self.session = session
        super.init()
    }
    
    func start() {
        guard status == .pending || status == .paused else { return }
        
        var urlRequest = URLRequest(url: request.source)
        urlRequest.timeoutInterval = 30.0
        
        for (key, value) in config.customHeaders {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        
        downloadTask = session.downloadTask(with: urlRequest)
        downloadTask?.resume()
        status = .downloading
    }
    
    func pause() {
        guard status == .downloading else { return }
        downloadTask?.suspend()
        status = .paused
    }
    
    func resume() {
        guard status == .paused else { return }
        downloadTask?.resume()
        status = .downloading
    }
    
    func cancel() {
        downloadTask?.cancel()
        status = .cancelled
    }
    
    func register(callBack: FileDownloadCallBack) {
        queue.async(flags: .barrier) { [weak self] in
            guard let self = self else { return }
            self.callbacks.append(callBack)
        }
    }
    
    private func notifyProgress() {
        let currentProgress = progress
        queue.async { [weak self] in
            guard let self = self else { return }
            for callback in self.callbacks {
                DispatchQueue.main.async {
                    callback.onProgress(currentProgress)
                }
            }
        }
    }
    
    private func notifyStatusChanged() {
        let currentStatus = status
        queue.async { [weak self] in
            guard let self = self else { return }
            for callback in self.callbacks {
                DispatchQueue.main.async {
                    callback.onStatusChanged(currentStatus)
                }
            }
        }
    }
    
    private func notifyCompleted(url: URL) {
        queue.async { [weak self] in
            guard let self = self else { return }
            for callback in self.callbacks {
                DispatchQueue.main.async {
                    callback.onCompleted(url)
                }
            }
        }
    }
    
    private func notifyFailed(error: Error) {
        queue.async { [weak self] in
            guard let self = self else { return }
            for callback in self.callbacks {
                DispatchQueue.main.async {
                    callback.onFailed(error)
                }
            }
        }
    }
    
  
}

extension URLSessionDownloadJob: URLSessionDownloadDelegate {
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        do {
            let destinationURL = URL(fileURLWithPath: request.destination)
            
            let directory = destinationURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
            
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            try FileManager.default.moveItem(at: location, to: destinationURL)
            
            status = .completed
            notifyCompleted(url: destinationURL)
        } catch {
            status = .failed(error)
            notifyFailed(error: error)
        }
    }
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let newProgress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        progress = newProgress
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            if (error as NSError).code == NSURLErrorCancelled {
                status = .cancelled
            } else {
                status = .failed(error)
                notifyFailed(error: error)
            }
        }
    }
}

public final class DownloadTask: @unchecked Sendable {
    public let id: UUID
    internal let job: DownloadJob
    
    private let statusLock = NSLock()
    private var _status: DownloadTaskStatus = .pending
    public private(set) var status: DownloadTaskStatus {
        get {
            statusLock.lock()
            defer { statusLock.unlock() }
            return _status
        }
        set {
            statusLock.lock()
            defer { statusLock.unlock() }
            _status = newValue
        }
    }
    
    private let progressLock = NSLock()
    private var _progress: Double = 0.0
    public private(set) var progress: Double {
        get {
            progressLock.lock()
            defer { progressLock.unlock() }
            return _progress
        }
        set {
            progressLock.lock()
            defer { progressLock.unlock() }
            _progress = newValue
        }
    }
    
    init(id: UUID, job: DownloadJob) {
        self.id = id
        self.job = job
        updateFromJob()
    }
    
    public func addDownloadCallback(callback: FileDownloadCallBack) {
        job.register(callBack: callback)
    }
    
    public func pause() {
        job.pause()
        updateFromJob()
    }
    
    public func resume() {
        job.resume()
        updateFromJob()
    }
    
    public func cancel() {
        job.cancel()
        updateFromJob()
    }
    
    internal func update(status: DownloadTaskStatus) {
        statusLock.lock()
        defer { statusLock.unlock() }
        _status = status
    }
    
    internal func update(progress: Double) {
        progressLock.lock()
        defer { progressLock.unlock() }
        _progress = progress
    }
    
    private func updateFromJob() {
        statusLock.lock()
        _status = job.status
        statusLock.unlock()
        
        progressLock.lock()
        _progress = job.progress
        progressLock.unlock()
    }
}

internal final class DefaultDownloader: NSObject, FileDownloader, @unchecked Sendable {
    private let config: FileDownloadConfig
    private let session: URLSession
    private let tasksLock = NSLock()
    private var _downloadTasks: [UUID: DownloadTask] = [:]
    
    private var downloadTasks: [UUID: DownloadTask] {
        get {
            tasksLock.lock()
            defer { tasksLock.unlock() }
            return _downloadTasks
        }
        set {
            tasksLock.lock()
            defer { tasksLock.unlock() }
            _downloadTasks = newValue
        }
    }
    
    private let queue = DispatchQueue(label: "downloader.queue", attributes: .concurrent)
    private let activeDownloadsLock = NSLock()
    private var _activeDownloads = 0
    private var activeDownloads: Int {
        get {
            activeDownloadsLock.lock()
            defer { activeDownloadsLock.unlock() }
            return _activeDownloads
        }
        set {
            activeDownloadsLock.lock()
            defer { activeDownloadsLock.unlock() }
            _activeDownloads = newValue
        }
    }
    
    private let pendingTasksLock = NSLock()
    private var _pendingTasks: [DownloadTask] = []
    private var pendingTasks: [DownloadTask] {
        get {
            pendingTasksLock.lock()
            defer { pendingTasksLock.unlock() }
            return _pendingTasks
        }
        set {
            pendingTasksLock.lock()
            defer { pendingTasksLock.unlock() }
            _pendingTasks = newValue
        }
    }
    
    init(config: FileDownloadConfig) {
        self.config = config
        
        let sessionConfig = URLSessionConfiguration.default
        sessionConfig.httpMaximumConnectionsPerHost = config.maxParallelDownloads
        sessionConfig.timeoutIntervalForRequest = 30.0
        sessionConfig.timeoutIntervalForResource = 300.0
        
        self.session = URLSession(configuration: sessionConfig)
        super.init()
        
       // self.session.delegateQueue =
        self.session.delegateQueue.qualityOfService = .utility
    }
    
    func download(_ request: DownloadRequest) -> DownloadTask {
        let taskId = UUID()
        let job = URLSessionDownloadJob(request: request, config: config, session: session)
        let downloadTask = DownloadTask(id: taskId, job: job)
        
        // Set delegate for URLSession job
        if let urlSessionJob = job as? URLSessionDownloadJob {
            session.delegateQueue.addOperation {
                // This ensures the delegate is properly set
            }
        }
        
        let internalCallback = InternalDownloadCallback(downloader: self, taskId: taskId)
        job.register(callBack: internalCallback)
        
        queue.async { [weak self, taskId] in
            guard let self = self else { return }
            
            self.tasksLock.lock()
            self._downloadTasks[taskId] = downloadTask
            self.tasksLock.unlock()
            
            if self.activeDownloads < self.config.maxParallelDownloads {
                self.startDownload(downloadTask)
            } else {
                self.pendingTasksLock.lock()
                self._pendingTasks.append(downloadTask)
                self.pendingTasksLock.unlock()
            }
        }
        
        return downloadTask
    }
    
    func pauseAll() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let tasks = self.downloadTasks
            for task in tasks.values {
                task.pause()
            }
        }
    }
    
    func resumeAll() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let tasks = self.downloadTasks
            for task in tasks.values {
                if task.status == .paused {
                    task.resume()
                }
            }
        }
    }
    
    func cancelAll() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let tasks = self.downloadTasks
            for task in tasks.values {
                task.cancel()
            }
            
            self.tasksLock.lock()
            self._downloadTasks.removeAll()
            self.tasksLock.unlock()
            
            self.pendingTasksLock.lock()
            self._pendingTasks.removeAll()
            self.pendingTasksLock.unlock()
            
            self.activeDownloads = 0
        }
    }
    
    func listAll() -> [DownloadTask] {
        return queue.sync { [weak self] in
            guard let self = self else { return [] }
            return Array(self.downloadTasks.values)
        }
    }
    
    private func startDownload(_ downloadTask: DownloadTask) {
        downloadTask.job.start()
        activeDownloadsLock.lock()
        _activeDownloads += 1
        activeDownloadsLock.unlock()
    }
    
    internal func downloadCompleted(taskId: UUID) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.activeDownloadsLock.lock()
            self._activeDownloads -= 1
            self.activeDownloadsLock.unlock()
            self.startNextPendingDownload()
        }
    }
    
    internal func downloadFailed(taskId: UUID) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.activeDownloadsLock.lock()
            self._activeDownloads -= 1
            self.activeDownloadsLock.unlock()
            self.startNextPendingDownload()
        }
    }
    
    internal func downloadCancelled(taskId: UUID) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.tasksLock.lock()
            self._downloadTasks.removeValue(forKey: taskId)
            self.tasksLock.unlock()
            
            self.activeDownloadsLock.lock()
            self._activeDownloads -= 1
            self.activeDownloadsLock.unlock()
            
            self.startNextPendingDownload()
        }
    }
    
    internal func updateTaskProgress(taskId: UUID, progress: Double) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.tasksLock.lock()
            self._downloadTasks[taskId]?.update(progress: progress)
            self.tasksLock.unlock()
        }
    }
    
    internal func updateTaskStatus(taskId: UUID, status: DownloadTaskStatus) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.tasksLock.lock()
            self._downloadTasks[taskId]?.update(status: status)
            self.tasksLock.unlock()
        }
    }
    
    private func startNextPendingDownload() {
        guard activeDownloads < config.maxParallelDownloads else { return }
        
        pendingTasksLock.lock()
        guard !_pendingTasks.isEmpty else {
            pendingTasksLock.unlock()
            return
        }
        let nextTask = _pendingTasks.removeFirst()
        pendingTasksLock.unlock()
        
        startDownload(nextTask)
    }
}

private final class InternalDownloadCallback: FileDownloadCallBack, @unchecked Sendable {
    private weak var downloader: DefaultDownloader?
    private let taskId: UUID
    
    init(downloader: DefaultDownloader, taskId: UUID) {
        self.downloader = downloader
        self.taskId = taskId
    }
    
    func onProgress(_ progress: Double) {
        downloader?.updateTaskProgress(taskId: taskId, progress: progress)
    }
    
    func onStatusChanged(_ status: DownloadTaskStatus) {
        downloader?.updateTaskStatus(taskId: taskId, status: status)
        
        switch status {
        case .completed:
            downloader?.downloadCompleted(taskId: taskId)
        case .failed:
            downloader?.downloadFailed(taskId: taskId)
        case .cancelled:
            downloader?.downloadCancelled(taskId: taskId)
        default:
            break
        }
    }
    
    func onCompleted(_ localURL: URL) {
        // Additional completion handling if needed
    }
    
    func onFailed(_ error: Error) {
        // Additional failure handling if needed
    }
}

public struct FileDownloaderFactory {
    public static func createDownloader(config: FileDownloadConfig = FileDownloadConfig()) -> FileDownloader {
        return DefaultDownloader(config: config)
    }
}

// MARK: - SwiftUI App Implementation



class DownloadItem: ObservableObject, Identifiable {
    let id = UUID()
    let fileName: String
    let sourceURL: URL
    
    @Published var progress: Double = 0.0
    @Published var status: DownloadTaskStatus = .pending
    @Published var localURL: URL?
    @Published var errorMessage: String?
    
    private var downloadTask: DownloadTask?
    
    init(fileName: String, sourceURL: URL) {
        self.fileName = fileName
        self.sourceURL = sourceURL
    }
    
    func setDownloadTask(_ task: DownloadTask) {
        self.downloadTask = task
        task.addDownloadCallback(callback: DownloadItemCallback(downloadItem: self))
    }
    
    func pause() {
        downloadTask?.pause()
    }
    
    func resume() {
        downloadTask?.resume()
    }
    
    func cancel() {
        downloadTask?.cancel()
    }
    
    var canPause: Bool {
        status == .downloading
    }
    
    var canResume: Bool {
        status == .paused
    }
    
    var canCancel: Bool {
        status == .downloading || status == .paused || status == .pending
    }
    
    var statusText: String {
        switch status {
        case .pending:
            return "Pending"
        case .downloading:
            return "Downloading"
        case .paused:
            return "Paused"
        case .completed:
            return "Completed"
        case .failed(let error):
            return "Failed: \(error.localizedDescription)"
        case .cancelled:
            return "Cancelled"
        }
    }
    
    var statusColor: Color {
        switch status {
        case .pending:
            return .orange
        case .downloading:
            return .blue
        case .paused:
            return .yellow
        case .completed:
            return .green
        case .failed:
            return .red
        case .cancelled:
            return .gray
        }
    }
}

private class DownloadItemCallback: FileDownloadCallBack {
    private weak var downloadItem: DownloadItem?
    
    init(downloadItem: DownloadItem) {
        self.downloadItem = downloadItem
    }
    
    func onProgress(_ progress: Double) {
        DispatchQueue.main.async {
            self.downloadItem?.progress = progress
        }
    }
    
    func onStatusChanged(_ status: DownloadTaskStatus) {
        DispatchQueue.main.async {
            self.downloadItem?.status = status
        }
    }
    
    func onCompleted(_ localURL: URL) {
        DispatchQueue.main.async {
            self.downloadItem?.localURL = localURL
        }
    }
    
    func onFailed(_ error: Error) {
        DispatchQueue.main.async {
            self.downloadItem?.errorMessage = error.localizedDescription
        }
    }
}

class DownloadManagerViewModel: ObservableObject {
    @Published var downloadItems: [DownloadItem] = []
    @Published var maxParallelDownloads: Int = 3
    @Published var showingAddDownload = false
    @Published var newDownloadURL = ""
    @Published var newDownloadFileName = ""
    
    private var fileDownloader: FileDownloader
    
    init() {
        let config = FileDownloadConfig()
        self.fileDownloader = FileDownloaderFactory.createDownloader(config: config)
    }
    
    func addDownload(fileName: String, sourceURL: URL) {
        let downloadItem = DownloadItem(fileName: fileName, sourceURL: sourceURL)
        downloadItems.append(downloadItem)
        
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let destinationPath = documentsPath.appendingPathComponent(fileName).path
        
        let request = DownloadRequest(source: sourceURL, destination: destinationPath)
        let downloadTask = fileDownloader.download(request)
        downloadItem.setDownloadTask(downloadTask)
    }
    
    func addCustomDownload() {
        guard !newDownloadURL.isEmpty,
              !newDownloadFileName.isEmpty,
              let url = URL(string: newDownloadURL) else {
            return
        }
        
        addDownload(fileName: newDownloadFileName, sourceURL: url)
        
        newDownloadURL = ""
        newDownloadFileName = ""
        showingAddDownload = false
    }
    
    func pauseAll() {
        fileDownloader.pauseAll()
    }
    
    func resumeAll() {
        fileDownloader.resumeAll()
    }
    
    func cancelAll() {
        fileDownloader.cancelAll()
        downloadItems.removeAll()
    }
    
    func updateMaxParallelDownloads() {
        let config = FileDownloadConfig(maxParallelDownloads: maxParallelDownloads)
        fileDownloader = FileDownloaderFactory.createDownloader(config: config)
    }
    
    var activeDownloadsCount: Int {
        downloadItems.filter { $0.status == .downloading }.count
    }
    
    var completedDownloadsCount: Int {
        downloadItems.filter { $0.status == .completed }.count
    }
    
    var failedDownloadsCount: Int {
        downloadItems.filter {
            if case .failed = $0.status { return true }
            return false
        }.count
    }
}

struct DownloadManagerView: View {
    @StateObject private var viewModel = DownloadManagerViewModel()
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                StatisticsHeaderView(viewModel: viewModel)
                ControlsView(viewModel: viewModel)
                Divider()
                
                if viewModel.downloadItems.isEmpty {
                    EmptyStateView()
                } else {
                    DownloadsListView(viewModel: viewModel)
                }
            }
            .navigationTitle("Download Manager")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Add Download") {
                        viewModel.showingAddDownload = true
                    }
                }
            }
            .sheet(isPresented: $viewModel.showingAddDownload) {
                AddDownloadView(viewModel: viewModel)
            }
        }
    }
}

struct StatisticsHeaderView: View {
    @ObservedObject var viewModel: DownloadManagerViewModel
    
    var body: some View {
        HStack(spacing: 20) {
            StatisticCard(title: "Active", count: viewModel.activeDownloadsCount, color: .blue)
            StatisticCard(title: "Completed", count: viewModel.completedDownloadsCount, color: .green)
            StatisticCard(title: "Failed", count: viewModel.failedDownloadsCount, color: .red)
            StatisticCard(title: "Total", count: viewModel.downloadItems.count, color: .purple)
        }
        .padding()
        .background(Color(.systemGray6))
    }
}

struct StatisticCard: View {
    let title: String
    let count: Int
    let color: Color
    
    var body: some View {
        VStack(spacing: 4) {
            Text("\(count)")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(color)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .cornerRadius(8)
    }
}

struct ControlsView: View {
    @ObservedObject var viewModel: DownloadManagerViewModel
    
    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Max Parallel Downloads:")
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Spacer()
                    
                    Text("\(viewModel.maxParallelDownloads)")
                        .font(.subheadline)
                        .fontWeight(.bold)
                        .foregroundColor(.blue)
                }
                
                Slider(
                    value: Binding<Double>(
                        get: { Double(viewModel.maxParallelDownloads) },
                        set: { viewModel.maxParallelDownloads = Int($0) }
                    ),
                    in: 1...10,
                    step: 1
                )
                .onChange(of: viewModel.maxParallelDownloads) { _ in
                    viewModel.updateMaxParallelDownloads()
                }
            }
            
            HStack(spacing: 12) {
                Button("Pause All") { viewModel.pauseAll() }
                    .buttonStyle(ControlButtonStyle(color: .orange))
                
                Button("Resume All") { viewModel.resumeAll() }
                    .buttonStyle(ControlButtonStyle(color: .blue))
                
                Button("Cancel All") { viewModel.cancelAll() }
                    .buttonStyle(ControlButtonStyle(color: .red))
            }
        }
        .padding()
    }
}

struct ControlButtonStyle: ButtonStyle {
    let color: Color
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline)
            .fontWeight(.medium)
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(color)
            .cornerRadius(8)
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 64))
                .foregroundColor(.secondary)
            
            Text("No Downloads")
                .font(.title2)
                .fontWeight(.medium)
                .foregroundColor(.secondary)
            
            Text("Tap 'Add Download' to start downloading files")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}

struct DownloadsListView: View {
    @ObservedObject var viewModel: DownloadManagerViewModel
    
    var body: some View {
        List {
            ForEach(viewModel.downloadItems) { item in
                DownloadItemRow(downloadItem: item)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
            .onDelete { indexSet in
                for index in indexSet {
                    let item = viewModel.downloadItems[index]
                    item.cancel()
                }
                viewModel.downloadItems.remove(atOffsets: indexSet)
            }
        }
        .listStyle(PlainListStyle())
    }
}

// MARK: - Download Item Row

struct DownloadItemRow: View {
    @ObservedObject var downloadItem: DownloadItem
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with file name and status
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(downloadItem.fileName)
                        .font(.headline)
                        .lineLimit(2)
                    
                    Text(downloadItem.statusText)
                        .font(.caption)
                        .foregroundColor(downloadItem.statusColor)
                        .fontWeight(.medium)
                }
                
                Spacer()
                
                // Action Buttons
                HStack(spacing: 8) {
                    if downloadItem.canPause {
                        Button(action: downloadItem.pause) {
                            Image(systemName: "pause.circle.fill")
                                .font(.title2)
                                .foregroundColor(.orange)
                        }
                    }
                    
                    if downloadItem.canResume {
                        Button(action: downloadItem.resume) {
                            Image(systemName: "play.circle.fill")
                                .font(.title2)
                                .foregroundColor(.blue)
                        }
                    }
                    
                    if downloadItem.canCancel {
                        Button(action: downloadItem.cancel) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.red)
                        }
                    }
                    
                    if downloadItem.status == .completed {
                        Button(action: {
                            // Open file location or preview
                            if let url = downloadItem.localURL {
                                // You can implement file opening logic here
                                print("Opening file at: \(url)")
                            }
                        }) {
                            Image(systemName: "doc.circle.fill")
                                .font(.title2)
                                .foregroundColor(.green)
                        }
                    }
                }
            }
            
            // Progress Bar and Percentage
            if downloadItem.status == .downloading || downloadItem.status == .paused {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Progress")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Spacer()
                        
                        Text("\(Int(downloadItem.progress * 100))%")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.blue)
                    }
                    
                    ProgressView(value: downloadItem.progress)
                        .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                }
            }
            
            // URL Info
            Text(downloadItem.sourceURL.absoluteString)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            
            // Error Message (if any)
            if let errorMessage = downloadItem.errorMessage {
                Text("Error: \(errorMessage)")
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.1))
                    .cornerRadius(4)
            }
        }
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.1), radius: 2, x: 0, y: 1)
    }
}

// MARK: - Add Download View

struct AddDownloadView: View {
    @ObservedObject var viewModel: DownloadManagerViewModel
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Download Details")) {
                    TextField("File Name", text: $viewModel.newDownloadFileName)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    TextField("Download URL", text: $viewModel.newDownloadURL)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                
                Section(header: Text("Quick Add")) {
                    Button("Sample Large Image (5MB)") {
                        viewModel.newDownloadFileName = "Large Sample Image"
                        viewModel.newDownloadURL = "https://picsum.photos/2000/2000"
                    }
                    
                    Button("Sample Video (10MB)") {
                        viewModel.newDownloadFileName = "Sample Video"
                        viewModel.newDownloadURL = "https://sample-videos.com/zip/10/mp4/SampleVideo_1280x720_1mb.mp4"
                    }
                    
                    Button("Sample PDF") {
                        viewModel.newDownloadFileName = "Sample Document"
                        viewModel.newDownloadURL = "https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf"
                    }
                }
            }
            .navigationTitle("Add Download")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Add") {
                        viewModel.addCustomDownload()
                    }
                    .disabled(viewModel.newDownloadFileName.isEmpty || viewModel.newDownloadURL.isEmpty)
                }
            }
        }
    }
}
