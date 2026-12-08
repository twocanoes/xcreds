//
//  XCredsUserSetup.swift
//
//

import ProductLicense
@available(macOS, deprecated: 11)
class XCredsUserSetup: XCredsBaseMechanism{

    @objc override func run() {
        xcredsSetup()
        TCSLogWithMark("~~~~~~~~~~~~~~~~~~~ XCredsUserSetup mech starting ~~~~~~~~~~~~~~~~~~~")

        TCSLogWithMark("checking to see if launchagent should be removed...")
        let fm = FileManager.default
        let launchAgentPath = "/Library/LaunchAgents/com.twocanoes.xcreds-launchagent.plist"
        let launchAgentExists = fm.fileExists(atPath: launchAgentPath)
        if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldRemoveMenuItemAutoLaunch.rawValue)==true, launchAgentExists == true {
            do {
                TCSLogWithMark("removing launch agent...")
                try fm.removeItem(atPath: launchAgentPath)
            }
            catch {
                TCSLogWithMark("error removing launch agent: \(error)")
            }
        }
        TCSLogWithMark("checking to see if need precreate accounts")

        if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.precreateUserAccounts.rawValue)==true{
            TCSLogWithMark("checking to see if need precreate accounts in DS")
            
            let namePrefix = DefaultsOverride.standard.string(forKey:PrefKeys.precreateUserPrefix.rawValue) ?? "xcuser"
            
            let availablePrecreated = PasswordUtils().availablePrecreatedAccounts(prefix: namePrefix)
            if availablePrecreated.count == 0 {
                var i = 1

                while true{
                    let currName = "\(namePrefix)\(i)"
                    
                    do {
                        TCSLogWithMark("looking for \(currName)")

                        let odRecord = try PasswordUtils.getLocalRecord(currName)
                        TCSLogWithMark("looking for _xcreds_oidc_iss")

                        let _ = try odRecord.values(forAttribute: "dsAttrTypeNative:_xcreds_oidc_iss") as? [String]
                        TCSLogWithMark("found")

                        i = i + 1
                    }
                    catch{
                        var defaultKeychain: SecKeychain? = nil
                        SecKeychainCopyDefault(&defaultKeychain)

                        
                        TCSLogWithMark("need to create")
                        
                        var password:String = ""
                        
                        var systemKeychain: SecKeychain?
                        var status = SecKeychainOpen("/Library/Keychains/System.keychain", &systemKeychain)
                        
                        
                        if status != 0 {
                            TCSLogWithMark("open keychain error: \(status)")
                        }
                        status = SecKeychainSetDefault(systemKeychain)
                        NSLog(SecCopyErrorMessageString(status, nil) as String? ?? "")

                        // Ensure default keychain gets reset at end of scope


                        if let systemKeychain = systemKeychain{
                            
                            if let precreatedUserAccountPassword = KeychainUtil().findPassword(serviceName: "xcreds", accountName: "precreated_password", keychain: systemKeychain){
                                TCSLogWithMark("Found precreated_password")
                                password  = precreatedUserAccountPassword.password
                            }
                            else {
                                TCSLogWithMark("Creating precreated_password")
                                password = UUID().uuidString
                                if KeychainUtil().updatePassword(serviceName: "xcreds", accountName: "precreated_password", pass: password, keychainPassword: nil, setACL: false)==false {
                                    
                                    TCSLogErrorWithMark("error setting precreated_password")
                                    
                                }
                            }
                            TCSLogWithMark("setting kAuthorizationEnvironment to precreate user account")

                            self.setContextString(type: kAuthorizationEnvironmentUsername, value: currName)
                            self.setContextString(type: kAuthorizationEnvironmentPassword, value: password)
                            self.setHint(type: .shouldPrecreateUserAccount,hint:true as NSSecureCoding)
                            setHint(type: .user, hint:  currName as NSSecureCoding)
                            setHint(type: .pass, hint: password as NSSecureCoding)
                            TCSLogWithMark()
                            setupLaunchdItems()
                            TCSLogWithMark("set up local record to be created.")
                            SecKeychainSetDefault(defaultKeychain)

                            let _ = allowLogin()
                            
                            return;
                        }
                        else {
                            TCSLogErrorWithMark("No access to system keychain")
                        }
                    }
                }
            }
        }
        TCSLogWithMark()
        removeLaunchdItems()

            
        let secureTokenUsers = try? SecureToken().secureTokenUsers()
        if let numberOfUsersWithoutSecureTokens = SecureToken().numberOfUsersWithSecureTokens(),
        DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldHideSecureTokenStatus.rawValue)==false,
           let secureTokenUsers = secureTokenUsers,
            secureTokenUsers.count>0{
            var secureTokenError = false
            if numberOfUsersWithoutSecureTokens != 0{
                secureTokenError=true
            }
            TCSLogWithMark("We have secure token users. setting hint")
            
            self.setHint(type: .secureTokenError,hint:secureTokenError as NSSecureCoding )
        }

        do {
            let secretKeeper = try SecretKeeper(label: "XCreds Encryptor", tag: "XCreds Encryptor")
            let userManager = UserSecretManager(secretKeeper: secretKeeper)

            let users = try userManager.uidUsers()
            if let keys = users.userDict?.keys, keys.count>0{
                TCSLogWithMark("setting up tap users");
                self.setHint(type: .rfidUsers, hint: users as NSSecureCoding)
            }
            TCSLogWithMark("checking to see if we should set admin credentials")
            var adminUser = try? userManager.adminCredentials()
            
            if adminUser==nil{
                adminUser=PasswordUtils().localAdminCredentialsFromPrefs()
            }
            if let adminUser = adminUser{
                
                TCSLogWithMark("Setting Admin User from secure file for keychain reset")
                self.setHint(type: .localAdmin, hint: adminUser )
                
                TCSLogWithMark("We have local admin. checking if it has a secure token")
                
                TCSLogWithMark("Checking preference for shouldSkipSettingSecureTokenForAdmin")

                if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldSkipSettingSecureTokenForAdmin.rawValue)==false{
                    TCSLogWithMark("shouldSkipSettingSecureTokenForAdmin false")

                }
                if StateFileHelper().fileExists(.secureTokenAttempted)==false {
                    TCSLogWithMark("secureTokenAttempted false")
                }
                
                if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldSkipSettingSecureTokenForAdmin.rawValue)==false, StateFileHelper().fileExists(.secureTokenAttempted)==false{
                    
                    if let _ = try? StateFileHelper().createFile(.secureTokenAttempted){
                        
                        TCSLogWithMark("Created dot file for secureTokenAttempted to make sure we don't loop if it doesn't work")
                    }
                    else {
                        TCSLogWithMark("error creating dot file for secureTokenAttempted")

                    }
                    TCSLog("checking for secure token")
                    if let secureTokenUsers = secureTokenUsers {
                        
                        TCSLogWithMark("Secure Token users obtained. Checking if our admin has a secure token, bootstrapTokenStatus, and is escrowed")
                

                        if secureTokenUsers.keys.contains(adminUser.username)==false, let status = try? SecureToken().bootstrapTokenStatus(), status.isEscrowed==true {
                            TCSLogWithMark("We have an escrowed bootstrap token so setting up to autologin with admin user and then return to login window before getting to desktop")
                            
                            self.setHint(type: .localAdmin, hint: adminUser )
                            self.setHint(type: .shouldSetAdminSecureToken,hint:true as NSSecureCoding)
                        }
                    }
                }
            }

            try? StateFileHelper().removeFile(.fileVaultLogin)

            if let credentials = getHint(type: .localAdmin) as? LocalAdminCredentials {
                TCSLogWithMark("local admin set in hints")

                TCSLogWithMark("checking to see if we should skip filevault login by seeing if shouldSkipFileVaultLoginAdmin pref is true")
                if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldSkipFileVaultLoginAdmin.rawValue)==true,
                   filevaultAuth(username: credentials.username, password: credentials.password) == true
                {
                    TCSLogWithMark("Successfully authenticated with FileVault using local admin.")
                    try? StateFileHelper().createFile(.fileVaultLogin)
                }
            }
            else {
                TCSLogWithMark("local admin not set in hints")

            }
        }
        catch {
            TCSLogWithMark(error.localizedDescription)
        }

        updateDSRecords()

        let _ = allowLogin()


    }

    func setupLaunchdItems(){
        TCSLogWithMark()
        let bundle = Bundle(path: "/Applications/XCreds.app")
        let completeUserSetup = bundle?.path(forResource: "com.twocanoes.xcreds_complete_usersetup", ofType: "plist")
        
        let screenLock = bundle?.path(forResource: "com.twocanoes.xcreds_screenlock", ofType: "plist")
        
        TCSLogWithMark(completeUserSetup ?? "")
        TCSLogWithMark(screenLock ?? "")
        
        if let completeUserSetup = completeUserSetup, let screenLock = screenLock,
           FileManager.default.fileExists(atPath: completeUserSetup), FileManager.default.fileExists(atPath: screenLock){
            TCSLogWithMark()
            do {
                TCSLogWithMark()

                if FileManager.default.fileExists(atPath: "/Library/LaunchAgents/com.twocanoes.xcreds_screenlock.plist")==false {
                    TCSLogWithMark()

                    try FileManager.default.copyItem(atPath: screenLock, toPath: "/Library/LaunchAgents/com.twocanoes.xcreds_screenlock.plist")
                }
                TCSLogWithMark()

                if FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/com.twocanoes.xcreds_complete_usersetup.plist")==false {
                    TCSLogWithMark()

                    try FileManager.default.copyItem(atPath: completeUserSetup, toPath: "/Library/LaunchDaemons/com.twocanoes.xcreds_complete_usersetup.plist")
                    
                    cliTask("/bin/launchctl load /Library/LaunchDaemons/com.twocanoes.xcreds_complete_usersetup.plist") { s in
                        
                    }
                }
            }
                
            catch{
                TCSLogWithMark("error copying files: \(error)")
            }

        }


    }
    func removeLaunchdItems(){
        TCSLogWithMark()
        do {
            TCSLogWithMark()
            
            if FileManager.default.fileExists(atPath: "/Library/LaunchAgents/com.twocanoes.xcreds_screenlock.plist") {
                try FileManager.default.removeItem(atPath: "/Library/LaunchAgents/com.twocanoes.xcreds_screenlock.plist")
            }
            
            if FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/com.twocanoes.xcreds_complete_usersetup.plist") {
                
                try FileManager.default.removeItem(atPath: "/Library/LaunchDaemons/com.twocanoes.xcreds_complete_usersetup.plist")
            }
        }
        catch {
            TCSLogWithMark("error removing files: \(error)")

        }

    }

    func updateDSRecords() {
        guard let nonSystemUsers = try? getAllNonSystemUsers() else{
            TCSLogWithMark("could not get non system users")
            return
        }

        for odRecord in nonSystemUsers {
            let userDetails = try? odRecord.recordDetails(forAttributes: nil)
            if let userDetails = userDetails {
                if let _ = try? odRecord.values(forAttribute: "dsAttrTypeNative:_xcreds_oidc_full_username") as? [String]{
                    TCSLogWithMark("user already has oidc full username")
                    continue
                }
                TCSLogWithMark("searching for user in user account")
                if let homeDirArray = userDetails["dsAttrTypeStandard:NFSHomeDirectory"] as? Array<String>, homeDirArray.count>0{
                    let homeDir = homeDirArray[0]
                    TCSLogWithMark("looking in \(homeDir) for ds_info.plist")
                    let appSupportFolder = homeDir + "/Library/Application Support/XCreds"
                    let plistPath = appSupportFolder + "/ds_info.plist"

                    TCSLogWithMark("looking in path \(plistPath)")
                    if FileManager.default.fileExists(atPath: plistPath){
                        TCSLogWithMark("found ds_info.plist")
                        do {
                            TCSLogWithMark("reading plist")
                            let dict = try PropertyListDecoder().decode([String:String].self, from: Data(contentsOf: URL(fileURLWithPath: plistPath)))
                            TCSLogWithMark("got plist")

                            if let currOIDCFullUsername = dict["_xcreds_oidc_full_username"],
                               let oidcUsername = dict["_xcreds_oidc_username"],
                               let subValue = dict["subValue"],
                               let issuerValue = dict["issuerValue"]
                            {
                                TCSLogWithMark("updating user account info")
                                try odRecord.setValue("1", forAttribute: "dsAttrTypeNative:_xcreds_oidc_updatedfromlocal")

                                try odRecord.setValue(currOIDCFullUsername, forAttribute: "dsAttrTypeNative:_xcreds_oidc_full_username")
                                try odRecord.setValue(oidcUsername, forAttribute: "dsAttrTypeNative:_xcreds_oidc_username")
                                try odRecord.setValue(subValue, forAttribute: "dsAttrTypeNative:_xcreds_oidc_sub")
                                try odRecord.setValue(issuerValue, forAttribute: "dsAttrTypeNative:_xcreds_oidc_iss")

                                
                                if let currKerberosPrincipal = dict["_xcreds_activedirectory_kerberosPrincipal"] {
                                    try odRecord.setValue(currKerberosPrincipal, forAttribute: "dsAttrTypeNative:_xcreds_activedirectory_kerberosPrincipal")
                                }
                                TCSLogWithMark("removing file")
                                try FileManager.default.removeItem(atPath: plistPath)

                            }
                        }
                        catch {
                            TCSLogWithMark("error decoding propertylist: \(error)")
                        }

                    }

                }
            }
        }
    }
}
