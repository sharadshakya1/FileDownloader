////
////  DownloadManagerViewModel.swift
////  DownloadLibrary
////
////  Created by Sharad Shakya on 28/07/25.
////
//
//import Foundation
//
//class DownloadManagerViewModel: ObservableObject {
//    @Published var downloadItems: [DownloadItem] = []
//    @Published var maxParallelDownloads: Int = 3
//    @Published var showingAddDownload = false
//    @Published var newDownloadURL = ""
//    @Published var newDownloadFileName = ""
//    
//    private var fileDownloader: FileDownloader
//    
//    init() {
//        let config = FileDownloadConfig()
//        self.fileDownloader = FileDownloaderFactory.createDownloader(config: config)
//        
//        // Add some sample downloads for demo
//        addSampleDownloads()
//    }
//    
//    private func addSampleDownloads() {
//        let sampleURLs = [
//            ("Sample Image 1", "https://picsum.photos/800/600?random=1"),
//            ("Sample Image 2", "https://picsum.photos/800/600?random=2"),
//            ("Sample Image 3", "https://picsum.photos/800/600?random=3"),
//            ("Sample PDF", "https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf"),
//            ("Sample Video", "https://sample-videos.com/zip/10/mp4/SampleVideo_1280x720_1mb.mp4")
//        ]
//        
//        for (name, urlString) in sampleURLs {
//            if let url = URL(string: urlString) {
//                addDownload(fileName: name, sourceURL: url)
//            }
//        }
//    }
//    
//    func addDownload(fileName: String, sourceURL: URL) {
//        let downloadItem = DownloadItem(fileName: fileName, sourceURL: sourceURL)
//        downloadItems.append(downloadItem)
//        
//        // Create destination path in Documents directory
//        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
//        let destinationPath = documentsPath.appendingPathComponent(fileName).path
//        
//        // Create download request
//        let request = DownloadRequest(source: sourceURL, destination: destinationPath)
//        
//        // Start download
//        let downloadTask = fileDownloader.download(request)
//        downloadItem.setDownloadTask(downloadTask)
//    }
//    
//    func addCustomDownload() {
//        guard !newDownloadURL.isEmpty,
//              !newDownloadFileName.isEmpty,
//              let url = URL(string: newDownloadURL) else {
//            return
//        }
//        
//        addDownload(fileName: newDownloadFileName, sourceURL: url)
//        
//        // Reset form
//        newDownloadURL = ""
//        newDownloadFileName = ""
//        showingAddDownload = false
//    }
//    
//    func pauseAll() {
//        fileDownloader.pauseAll()
//    }
//    
//    func resumeAll() {
//        fileDownloader.resumeAll()
//    }
//    
//    func cancelAll() {
//        fileDownloader.cancelAll()
//        downloadItems.removeAll()
//    }
//    
//    func updateMaxParallelDownloads() {
//        let config = FileDownloadConfig(maxParallelDownloads: maxParallelDownloads)
//        fileDownloader = FileDownloaderFactory.createDownloader(config: config)
//    }
//    
//    var activeDownloadsCount: Int {
//        downloadItems.filter { $0.status == .downloading }.count
//    }
//    
//    var completedDownloadsCount: Int {
//        downloadItems.filter { $0.status == .completed }.count
//    }
//    
//    var failedDownloadsCount: Int {
//        downloadItems.filter {
//            if case .failed = $0.status { return true }
//            return false
//        }.count
//    }
//}
