//
//  FileHelper.swift
//  XCreds
//
//  Created by Timothy Perfitt on 12/12/26.
//


struct XCredsAppState
{
   
    enum AppStateError:Error {
        case InvalidApplicationSupport
    }
    struct AppState:Codable{
        var precreateUserActivate:Bool = false
    }
    
    static let shared = XCredsAppState()
    
    func currentAppState() throws ->AppState{
        let decoder = PropertyListDecoder()
        TCSLogWithMark("getting app state path")
        let appStateFilePath = try appStateFilePath()
        if FileManager.default.fileExists(atPath: appStateFilePath), let fileContents = FileManager.default.contents(atPath: appStateFilePath), let appState =  try? decoder.decode(AppState.self, from: fileContents) {
            TCSLogWithMark("returning app state")
            TCSLogWithMark("app state precreate is \(appState.precreateUserActivate.description)")

            return appState
            
        }
        
        return AppState()
    }
    
    func updateAppState(appState:AppState) throws {
        TCSLogWithMark("Updating app state")
        let encoder = PropertyListEncoder()
        
        let encoded = try encoder.encode(appState)
        TCSLogWithMark("writing app state")

        try encoded.write(to: URL(fileURLWithPath: appStateFilePath()))

    }
    
    func applicationSupportPath() throws -> String {
        let applicationSupportURLs = FileManager.default.urls(for: .applicationSupportDirectory, in: .localDomainMask)
        guard applicationSupportURLs.count>0, let applicationSupportURL = applicationSupportURLs.first  else {
            TCSLogWithMark("InvalidApplicationSupport")
            throw AppStateError.InvalidApplicationSupport
        }

        return applicationSupportURL.path(percentEncoded: false)

    }
    func appStateFilePath() throws -> String{
        
        let applicationSupportPath = try applicationSupportPath()
        
        let filePathDirectory = applicationSupportPath + "xcreds"
        let filePath = filePathDirectory + "/state.plist"
        if FileManager.default.fileExists(atPath: filePathDirectory) == false {
            try FileManager.default.createDirectory(at: URL(filePath: filePathDirectory), withIntermediateDirectories: true)
        }
        TCSLogWithMark("app state path is \(filePath)")

        return filePath
        
        
    }
}
