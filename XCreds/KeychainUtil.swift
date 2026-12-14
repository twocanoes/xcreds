//
//  KeychainUtil.swift
//  NoMAD
//
//  Created by Joel Rennich on 8/7/16.
//  Copyright © 2016 Trusource Labs. All rights reserved.
//

// class to manage all keychain interaction

enum KeychainError: Error {
    case notConnected
    case notLoggedIn
    case noPasswordExpirationTime
    case ldapServerLookup
    case ldapNamingContext
    case ldapServerPasswordExpiration
    case ldapConnectionError
    case userPasswordSetDate
    case userHome
    case noStoredPassword
    case storedPasswordWrong
}


import OSLog
import Foundation
import Security

struct certDates {
    var serial : String
    var expireDate : Date
}
struct PasswordItem{
    
    var username: String
    var password: String
    var keychainItem: SecKeychainItem
    
}
class KeychainUtil {

//    var myErr: OSStatus
//    let serviceName = "xcreds"

//    var myKeychainItem: SecKeychainItem?

    init() {
        myErr = 0
    }

    var myErr: OSStatus


    public func systemKeychain()  throws -> SecKeychain? {
        TCSLogWithMark()
        var keychain:SecKeychain?
        if SecKeychainCopyDomainDefault(SecPreferencesDomain.system, &keychain) != errSecSuccess {
            throw NSError(domain: "keychain error", code: -1)
        }
        
        if let keychain = keychain {
            return keychain
        }
        return nil
    }
//    public func savePreCreatedUserPasswordToSystemKeychain(password:String) throws {
//
//        if let passwordItem = try precreatedUserPasswordFromSystemKeychain(){
//            if deletePassword(keychainItem: passwordItem.keychainItem) != errSecSuccess {
//                throw NSError(domain: "keychain error", code: -1)
//            }
//        }
//        let secKeychainItem = setPassword(serviceName: serviceName, accountName: accountName, pass: pass, keychainPassword: keychainPassword,keychain: keychain)
//        
//    }
//    public func precreatedUserPasswordFromSystemKeychain() throws -> PasswordItem? {
//        guard let systemKeychain = try systemKeychain() else {
//            throw NSError(domain: "keychain error", code: -1)
//
//        }
//            
//        if let passwordItem=findPassword(serviceName: "xcreds", accountName: "precreateduser", keychain:systemKeychain){
//            return passwordItem
//        }
//        return nil
//
//    }

    // find if there is an existing account password and return it or throw
    @available(macOS, deprecated: 10.10)
    func findPassword(serviceName:String, accountName:String?,keychain:SecKeychain?=nil) -> PasswordItem? {
        TCSLogWithMark("findPassword")
        var passLength: UInt32 = 0
        var passPtr: UnsafeMutableRawPointer? = nil
        var keychainItem: SecKeychainItem?
        TCSLogWithMark("Finding \(serviceName) in keychain")
        
        var keychainToUse:SecKeychain?
        var userKeychain:SecKeychain?
        
        TCSLogWithMark("find password for account:\(String(describing: accountName)) service:(serviceName)")

        
        if let keychain = keychain {
            os_log("using provided keychain")
            keychainToUse=keychain
        }
        else {
            os_log("using user keychain")

            if SecKeychainCopyDomainDefault(SecPreferencesDomain.user, &userKeychain) != errSecSuccess {
                os_log("error getting user keychain")
                return nil
            }

            if let userKeychain = userKeychain {
                keychainToUse = userKeychain
            }
            else {
                os_log("keychain is nil. returning.")
                return nil
            }
        }
        TCSLogWithMark("SecKeychainFindGenericPassword")
        let myErr = SecKeychainFindGenericPassword(keychainToUse, UInt32(serviceName.count), serviceName, UInt32((accountName ?? "").count), accountName, &passLength, &passPtr, &keychainItem)


        if myErr == OSStatus(errSecSuccess) {
            let password = NSString(bytes: passPtr!, length: Int(passLength), encoding: String.Encoding.utf8.rawValue)
            guard let password = password, (password as String).isEmpty == false else {
                return nil
            }
            TCSLogWithMark("\(serviceName) found in keychain")


            var account=""
            if let keychainItem=keychainItem {
                var attributeTags = [SecItemAttr.accountItemAttr.rawValue]
                var formatConstants = [UInt32(CSSM_DB_ATTRIBUTE_FORMAT_STRING)]
                
                var attributeInfo = SecKeychainAttributeInfo(count: 1, tag: &attributeTags, format: &formatConstants)
                
                var attrList: UnsafeMutablePointer<SecKeychainAttributeList>? = nil
                
                let res = SecKeychainItemCopyAttributesAndData(keychainItem, &attributeInfo, nil, &attrList,nil,nil);
                
                let accountAttribute = attrList?.pointee.attr?.pointee
                
                if let data=accountAttribute?.data {
                    account = String(bytesNoCopy: data, length: Int((accountAttribute?.length)!),
                                     encoding: String.Encoding.utf8, freeWhenDone: false)!
                }
                
                
                
                TCSLogWithMark()
                
                
                return PasswordItem(username: account, password: password as String, keychainItem: keychainItem)
            }
            return nil
        } else {
            TCSLogErrorWithMark("\(serviceName) not found in keychain")
            return nil
        }
    }
    @available(macOS, deprecated: 10.10)

    func trustedApps() -> [SecTrustedApplication] {
        var trust : SecTrustedApplication? = nil
        var secApps = [ SecTrustedApplication ]()

        if FileManager.default.fileExists(atPath: "/Applications/XCreds.app", isDirectory: nil) {
            let status = SecTrustedApplicationCreateFromPath("/Applications/XCreds.app", &trust)
            if status == 0 {
                secApps.append(trust!)
            }
            else {
                TCSLogWithMark("error appending trust for XCreds.app")

            }
        }
       
        
        if FileManager.default.fileExists(atPath: "/Applications/XCreds.app/Contents/Resources/XCreds Login Autofill.app/Contents/PlugIns/XCreds Login Password.appex", isDirectory: nil) {
            let res = SecTrustedApplicationCreateFromPath("/Applications/XCreds.app/Contents/Resources/XCreds Login Autofill.app/Contents/PlugIns/XCreds Login Password.appex", &trust)
            if res == 0 {
                secApps.append(trust!)
            }
            else {
                TCSLogWithMark("error appending trust for autofill")

            }
        }
        if FileManager.default.fileExists(atPath: "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/authorizationhost.bundle/Contents/XPCServices/authorizationhosthelper.x86_64.xpc", isDirectory: nil) {
            let res = SecTrustedApplicationCreateFromPath("/System/Library/Frameworks/Security.framework/Versions/A/MachServices/authorizationhost.bundle/Contents/XPCServices/authorizationhosthelper.x86_64.xpc", &trust)
            if res == 0 {
                secApps.append(trust!)
            }
            else {
                TCSLogWithMark("error appending trust for authorizationhost")
                
            }
        }
        if FileManager.default.fileExists(atPath: "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/authorizationhost.bundle/Contents/XPCServices/authorizationhosthelper.arm64.xpc", isDirectory: nil) {
            let res = SecTrustedApplicationCreateFromPath("/System/Library/Frameworks/Security.framework/Versions/A/MachServices/authorizationhost.bundle/Contents/XPCServices/authorizationhosthelper.arm64.xpc", &trust)
            if res == 0 {
                secApps.append(trust!)
            }
            else {
                TCSLogWithMark("error appending trust for authorizationhost")
                
            }

        }
        
        if FileManager.default.fileExists(atPath: "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/XPCServices/SecurityAgentHelper-x86_64.xpc", isDirectory: nil) {
            let res = SecTrustedApplicationCreateFromPath("/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/XPCServices/SecurityAgentHelper-x86_64.xpc", &trust)
            if res == 0 {
                secApps.append(trust!)
            }
            else {
                TCSLogWithMark("error appending trust for SecurityAgentHelper")
                
            }

        }
        if FileManager.default.fileExists(atPath: "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/XPCServices/SecurityAgentHelper-arm64.xpc", isDirectory: nil) {
            let res = SecTrustedApplicationCreateFromPath("/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/XPCServices/SecurityAgentHelper-arm64.xpc", &trust)
            if res == 0 {
                secApps.append(trust!)
            }
            else {
                TCSLogWithMark("error appending trust for SecurityAgentHelper")
                
            }
        }

        
        
        return secApps
    }

    // set the password
    @available(macOS, deprecated: 10.10)

    func setPassword(serviceName:String, accountName: String, pass: String, keychainPassword:String?, keychain:SecKeychain?=nil, setACL:Bool = true) -> SecKeychainItem? {
        
        
        let account = accountName
        let passwordData = pass.data(using: String.Encoding.utf8)!
        var secAccess:SecAccess?
        var keychainItem:CFTypeRef?
        var prompt = SecKeychainPromptSelector()
        var aclArray : CFArray? = nil
        var appList: CFArray? = nil
        var desc: CFString? = nil
        
        var keychainToUse:SecKeychain
        var userKeychain:SecKeychain?
        
        TCSLogWithMark("Setting password for account:\(accountName) service:(serviceName)")

        
        if let keychain = keychain {
            os_log("using provided keychain")
            keychainToUse=keychain
        }
        else {
            os_log("using user keychain")

            if SecKeychainCopyDomainDefault(SecPreferencesDomain.user, &userKeychain) != errSecSuccess {
                os_log("error getting user keychain")
                return nil
            }

            if let userKeychain = userKeychain {

                keychainToUse = userKeychain
            }
            else {
                os_log("keychain is nil. returning.")
                return nil
            }
        }


        if setACL==false {
            
            let attributes: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                        kSecAttrAccount as String: account,
                                        kSecAttrService as String: serviceName,
                                        kSecValueData as String: passwordData,
                                         kSecUseKeychain as String:keychainToUse as Any,
                                        kSecReturnRef as String: true
            ]
            
            TCSLogWithMark("Calling SecItemAdd, returning new keychain item (generic password)")
            let res = SecItemAdd(attributes as CFDictionary, &keychainItem)
            if  res != OSStatus(errSecSuccess)  {
                TCSLogWithMark("Error SecItemAdd: \(res) ")
                return nil
            }
            let secKeychainItem = keychainItem as! SecKeychainItem

            return secKeychainItem
        }
        TCSLogWithMark("Creating ACL")
        //create the default ACLs as SecAccess so we can modify them
        SecAccessCreate(accountName as CFString, nil, &secAccess)
        
        guard let secAccess = secAccess else {
            TCSLogWithMark("Error setting ACL")
            return nil
        
        }
        
        //In order to not get prompted, the app that are allowed to use the
        // ACLAuthorizationDecrypt operation
        //must be included when the ACLs are created.
        //convert the ACLs to a list and then go through them
        //and modify ACLAuthorizationDecrypt. ACLAuthorizationDecrypt is the right
        //that is needed to give apps access to a password
        //adding the app path is not enough; the team id needs to
        //be added to the partition ACL, but we can't create that ACL.
        //We have create the ACLs and then the partition ACL gets added.
        //We then loop over, find it, and modify it.
        
        //convert opaque secAccess to an array
        SecAccessCopyACLList(secAccess, &aclArray)
        //get a list of the trusted apps to share the password
        let secApps = trustedApps()
         
        //loop over them looking for ACLAuthorizationDecrypt
        for acl in aclArray as! Array<SecACL> {
            SecACLCopyContents(acl, &appList, &desc, &prompt)
            let authArray = SecACLCopyAuthorizations(acl)
            
            //set the apps that are allowed to have access to the password item
            if (authArray as! [String]).contains("ACLAuthorizationDecrypt") {
                
                TCSLogWithMark("Found ACLAuthorizationDecrypt.")
                SecACLSetContents(acl, secApps as CFArray, "" as CFString, prompt)
                continue
            }
        }
                
        let attributes: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: account,
                                    kSecAttrService as String: serviceName,
                                    kSecValueData as String: passwordData,
                                    kSecAttrAccess as String: secAccess as SecAccess,
                                     kSecUseKeychain as String:keychainToUse as Any,
                                    kSecReturnRef as String: true
        ]
        
        TCSLogWithMark("Calling SecItemAdd, returning new keychain item (generic password)")
        let res = SecItemAdd(attributes as CFDictionary, &keychainItem)
        if  res != OSStatus(errSecSuccess)  {
            TCSLogWithMark("Error SecItemAdd: \(res) ")
            return nil
        }
        
        let secKeychainItem = keychainItem as! SecKeychainItem
        var accessControlList: SecAccess? = nil

        
        var err = SecKeychainItemCopyAccess(secKeychainItem, &accessControlList)
        
        guard let accessControlList = accessControlList else {
            
            TCSLogWithMark("invalid accessControlList: \(err)")
            return nil

        }
        //turn the opaque accessControlList to an array of secACLs
        //so we can iterate over them
        SecAccessCopyACLList(accessControlList, &aclArray)

        //iterate over the acls in the array
        //when the acl in the array changes, it changes the items
        //in the accessControlList but doesn't change the
        //access control list in the secKeychainItem until
        //SecKeychainItemSetAccessWithPassword is called
        
        for acl in aclArray as! Array<SecACL> {
            
            //each ACL has one or more auth operations
            //a list of apps that have access to those operations
            //and a prompt selector. the prompt selector is the default
            //since macOS seems to want to prompt on everything regardless
            
            SecACLCopyContents(acl, &appList, &desc, &prompt)
            
            //For this ACL, get the operations that it covers
            
            let authArray = SecACLCopyAuthorizations(acl)
            
            //see if it is ACLAuthorizationPartitionID, which is the
            //ACL that allows access by team id.
            if (authArray as! [String]).contains("ACLAuthorizationPartitionID") {
                TCSLogWithMark("Found ACLAuthorizationPartitionID.")
                
                // pull in the description that is a plist
                let rawData = Data.init(fromHexEncodedString: desc! as String)
                var format: PropertyListSerialization.PropertyListFormat = .xml
                
                var propertyListObject = [ String: [String]]()
                
                do {
                    propertyListObject = try PropertyListSerialization.propertyList(from: rawData!, options: [], format: &format) as! [ String: [String]]
                } catch {
                    TCSLogWithMark("No teamid in ACLAuthorizationPartitionID.")
                }
                let teamIds = [ "apple:", "teamid:UXP6YEHSPW" ]
                
                propertyListObject["Partitions"] = teamIds
                
                // now serialize it back into a plist
                
                let xmlObject = try? PropertyListSerialization.data(fromPropertyList: propertyListObject as Any, format: format, options: 0)
                
                // now that all ACLs has been adjusted, we can update the item
                
                err = SecACLSetContents(acl, secApps as CFArray, xmlObject!.hexEncodedString() as CFString, prompt)
                
                if err == 0 {
                    TCSLogWithMark("SecACLSetContents success")
                }
                else {
                    TCSLogWithMark("error SecACLSetContents")
                }
                

            }
            
        }
        
        
        //we really should be using SecKeychainItemSetAccess but it always errors if you change
        //the partition ID.
        
        if let keychainPassword = keychainPassword {
            err = SecKeychainItemSetAccessWithPassword(secKeychainItem, accessControlList, UInt32(strlen(keychainPassword.cString(using: .utf8) ?? [])), keychainPassword.cString(using: .utf8) ?? [] )
            
            if err == 0 {
                TCSLogWithMark("SecKeychainItemSetAccessWithPassword success")
            }
            else {
                TCSLogWithMark("error SecKeychainItemSetAccessWithPassword: \(err)")
            }
        }

        return secKeychainItem


    }
    @available(macOS, deprecated: 10.10)

    func updatePassword(serviceName:String, accountName: String, pass: String, keychainPassword:String?, keychain:SecKeychain?=nil, setACL:Bool=true) -> Bool {
        let passwordItem = findPassword(serviceName: serviceName, accountName: accountName, keychain: keychain)
        if let passwordItem = passwordItem {
            let _ = deletePassword(keychainItem: passwordItem.keychainItem)
        }
        TCSLogWithMark("setting new password for \(accountName) \(serviceName)")

        let secKeychainItem = setPassword(serviceName: serviceName, accountName: accountName, pass: pass, keychainPassword: keychainPassword,keychain: keychain, setACL: setACL)
        if secKeychainItem == nil {
            TCSLogErrorWithMark("setting new password FAILURE: accountname:\(accountName)")
            return false
        }
        TCSLogWithMark("setting new password success")
        return true
    }

    // delete the password from the keychain
    @available(macOS, deprecated: 11)
    func deletePassword(keychainItem:SecKeychainItem) -> OSStatus {
        return SecKeychainItemDelete(keychainItem)

    }

    @available(macOS, deprecated: 10.10)
    func clearPasswords(serviceName:String,keychain:SecKeychain?=nil) -> Bool {
        findAndDelete(serviceName: serviceName, accountName: nil, keychain: keychain)
    }
    // convience functions
    @available(macOS, deprecated: 11)
    func findAndDelete(serviceName: String, accountName: String?, keychain:SecKeychain?=nil) -> Bool {
        
        while true {
            guard let passwordItem = findPassword(serviceName: serviceName, accountName:accountName,keychain: keychain) else {
                break
            }
            let res = deletePassword(keychainItem: passwordItem.keychainItem)
            if res != 0  {
                return false
            }
                      

        }
        return true //on password found so don't delete and return true
    }
    func manageKeychainPasswordsInternet(newPassword: String) {
        // get the items to update
        
        
        let changeItems = UserDefaults.standard.dictionary(forKey: PrefKeys.keychainItemsInternet.rawValue)
        var changes = 0
        var changeSecItems = [SecKeychainItem]()
        var changeACLItems = [SecKeychainItem]()
        
        // bail if there's nothing to update
        
        if changeItems?.count == 0 || changeItems == nil {
            TCSLogWithMark("No keychain internet items to update.")
            return
        }
        
        let allItems = findAllItems(internetPassword: true)  as! CFArray as Array
        
        if allItems == nil {
//            myLogger.logit(.debug, message: "No keychain internet items found.")
            return
        }

        for prefItem in changeItems! {
            
            var noACL = false
            
            let account = (prefItem.value as! String).variableSwap()
            
            if prefItem.key.contains("<<noACL>>") {
                noACL = true
            }
            
            let serverURL = URL.init(string:(prefItem.key).variableSwap())
            
            if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.keychainItemsDebug.rawValue) {
                print("***Item to look for***")
                print(account)
                print(serverURL?.absoluteString as Any)
            }
            
            for item in allItems {
                let itemAccount = (item["acct"] ?? "None")
//                let itemService = (item["svce"] ?? "None")
//                let itemLabel = (item["labl"] ?? "None")
                let itemRef = (item["v_Ref"] ?? "None")
                let itemPort = (item["port"] ?? "None")
                let itemProtocol = (item["ptcl"] ?? "None")
                let itemServer = (item["srvr"] ?? "None")
                
                if itemServer as? String == serverURL?.host {
                    
                    var fullMatch = true

                    if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.keychainItemsDebug.rawValue) {

                    print("Found potential match...")
                    print("\tChecking for full match...")
                    print("")
                    print("\tKeychain Item account: \(itemAccount as? String ?? "NONE")")
                    print("\tPref item account: \(account)")
                    }
                    
                    if ((itemAccount as? String ?? "ANY").lowercased() == account.lowercased()) || account == "<<ANY>>" {
                        print("\t\tAccount matches")
                    } else {
                        fullMatch = false
                    }
                    
                    if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.keychainItemsDebug.rawValue) {
                    print("")
                    print("\tKeychain Item protocol: \(String(describing: itemProtocol))")
                    print("\tPref item protocol: \(String(describing: serverURL?.scheme))")
                    }
                    
                    if let proto = itemProtocol as? String {
                        if !(proto == getSchemeNumber(scheme: serverURL?.scheme ?? "NONE", proxy: prefItem.key.contains("<<proxy>>"))) {
                            fullMatch = false
                        } else {
                            print("\t\tProtocols match")
                        }
                    } else {
                        print("No protocol set for Keychain item.")
                    }
                    
                    if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.keychainItemsDebug.rawValue) {
                        print("")
                        print("\tKeychain Item port: \(String(describing: itemPort))")
                        print("\tPref Item Port: \(String(describing: serverURL?.port))")
                    }
                    
                    if itemPort as! Int != 0 {
                        if itemPort as? Int ?? 0 == serverURL?.port {
                            print("\t\tPort matches")
                        } else {
                            fullMatch = false
                        }
                    } else {
                        print("No port set, so matching")
                    }
                    
                    if fullMatch {
                        changes += 1
                        if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.keychainItemsDebug.rawValue) {
                            print("***")
                            print("Found a full match")
                            print("***")
                        }
                        changeSecItems.append(itemRef as! SecKeychainItem)
                        
                        if noACL {
                            changeACLItems.append(itemRef as! SecKeychainItem)
                        }

                    }
                }
            }
        }
        
        if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.keychainItemsDebug.rawValue) {
            print("***")
            print("Total matches: \(String(describing: changes))")
        }
        
        if changes > 0 {
            changePasswords(items: changeSecItems, newPassword: newPassword, aclChanges: changeACLItems)
        }
    }
    
    fileprivate func changePasswords(items: [SecKeychainItem], newPassword: String, aclChanges: [SecKeychainItem]? ) {
        
        SecKeychainSetUserInteractionAllowed(false)

        let attrToUpdate: [String:AnyObject] = [
            kSecValueData as String: newPassword.data(using: .utf8) as AnyObject
        ]
        
        var itemSearch: [String:AnyObject] = [
            kSecClass as String: kSecClassInternetPassword as AnyObject,
            kSecMatchLimit as String : kSecMatchLimitAll as AnyObject,
            ]
        
        
        var itemAccess: SecAccess? = nil
        var secApp: SecTrustedApplication? = nil
        var myACLs : CFArray? = nil
        
        for item in items {
            
            var noACL = false
            
            if aclChanges?.contains(item) ?? false {
                noACL = true
            }
            
            itemSearch[kSecValueRef as String ] = item as AnyObject
            
            myErr = SecKeychainItemCopyAccess(item, &itemAccess)
            
            myErr = SecTrustedApplicationCreateFromPath( nil, &secApp)
            
            // Decode ACL
            
            SecAccessCopyACLList(itemAccess!, &myACLs)
            
            var appList: CFArray? = nil
            var desc: CFString? = nil
            
            var prompt = SecKeychainPromptSelector()
            
            for acl in myACLs as! Array<SecACL> {
                SecACLCopyContents(acl, &appList, &desc, &prompt)
                let authArray = SecACLCopyAuthorizations(acl)
                var newACL : SecACL?
                
                if !(authArray as! [String]).contains("ACLAuthorizationPartitionID") && !(authArray as! [String]).contains("ACLAuthorizationExportClear") {
                    continue
                }
                
                if (authArray as! [String]).contains("ACLAuthorizationExportClear") {
                    
                    if noACL {
                        myErr = SecACLSetContents(acl, nil, desc!, prompt)
                    
                        // smack it again to set the ACL
                    
                        myErr = SecKeychainItemSetAccessWithPassword(item, itemAccess!, UInt32(newPassword.count), newPassword)
                    }
                    continue
                }
                
                // pull in the description that's really a functional plist <sigh>
                
                let rawData = Data.init(fromHexEncodedString: desc! as String)
                var format: PropertyListSerialization.PropertyListFormat = .xml
                
                var propertyListObject = try? PropertyListSerialization.propertyList(from: rawData!, options: [], format: &format) as! [ String: [String]]
                
                // add in the team ID that NoMAD is signed with if it doesn't already exist
                
                if !(propertyListObject!["Partitions"]?.contains("teamid:AAPZK3CB24"))! {
                    propertyListObject!["Partitions"]?.append("teamid:AAPZK3CB24")
                }
                
                if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.keychainItemsDebug.rawValue) {
//                    myLogger.logit(.debug, message: String(describing: propertyListObject))
                }
                
                // now serialize it back into a plist
                
                let xmlObject = try? PropertyListSerialization.data(fromPropertyList: propertyListObject as Any, format: format, options: 0)
                
                
                myErr = SecKeychainItemSetAccessWithPassword(item, itemAccess!, UInt32(newPassword.count), newPassword)
                
                // now that all ACLs has been adjusted, we can update the item
                
                myErr = SecItemUpdate(itemSearch as CFDictionary, attrToUpdate as CFDictionary)
                
                // now add NoMAD and the original apps back into the property object
                
                myErr = SecACLSetContents(acl, appList, xmlObject!.hexEncodedString() as CFString, prompt)
                
                // smack it again to set the ACL
                
                myErr = SecKeychainItemSetAccessWithPassword(item, itemAccess!, UInt32(newPassword.count), newPassword)
            }
            
            //myErr = SecKeychainItemSetAccessWithPassword(item, itemAccess!, UInt32(newPassword.count), newPassword)
            
            if myErr != 0 {
//                myLogger.logit(.base, message: "Error setting keychain ACL.")
            }
        }
        
        SecKeychainSetUserInteractionAllowed(true)

    }
    func findAllItems(internetPassword: Bool) -> [AnyObject]? {
        
        var searchReturn: AnyObject? = nil
        var myErr = OSStatus()
        
        var searchTerms : [ String : AnyObject ] = [
            kSecReturnAttributes as String: true as AnyObject,          // return attributes for things we find
            kSecReturnRef as String : true as AnyObject,                // return the SecKeychain reference
            kSecMatchLimit as String : kSecMatchLimitAll as AnyObject   // return all matches
        ]
        
        if internetPassword {
            searchTerms[kSecClass as String] = kSecClassInternetPassword as AnyObject
        } else {
            searchTerms[kSecClass as String] = kSecClassGenericPassword as AnyObject
        }
        
        // Now search for the items
        
        myErr = SecItemCopyMatching(searchTerms as CFDictionary, &searchReturn)
        
        if myErr != 0 {
            print("Error while searching, try different terms.")
            exit(0)
        }
        
        let items = searchReturn as! CFArray as Array
        
        return items
    }
    func getSchemeNumber(scheme: String, proxy: Bool=false) -> String {
        
        // first see if we're a proxy
        
        if proxy {
            switch scheme {
            case "http":
                return "htpx"
            case "https" :
                return "htsx"
            default :
                break
            }
        }
        
        switch scheme {
        case "ftp" :
            return "ftp"
        case "http" :
            return "http"
        case "https" :
            return "htps"
        case "cifs" :
            return "cifs"
        case "smb" :
            // this needs a trailing space to be a 4Char code <sigh>
            return "smb "
        default :
            return scheme
        }
    }
}
