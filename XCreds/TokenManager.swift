//
//  TokenManager.swift
//  xCreds
//
//  Created by Timothy Perfitt on 4/5/22.
//
import Foundation
import OIDCLite

struct IDToken:Decodable {
    let iss,sub:String
    let aud:StringOrArray
    let iat, exp:Int
    let email:String?
    let unique_name, given_name,family_name,name:String?

    enum CodingKeys: String, CodingKey {
        case iss,sub,aud,name,given_name,family_name,email,iat,exp, unique_name

    }
}

enum StringOrArray:Decodable{
    case string(String)
    case array([String])

    init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let x = try? container.decode(String.self) {
                self = .string(x)
                return
            }
            if let x = try? container.decode([String].self) {
                self = .array(x)
                return
            }
            throw DecodingError.typeMismatch(StringOrArray.self, DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Wrong type for Names"))
        }
}
protocol TokenManagerFeedbackDelegate {
    func tokenError(_ err:String)
    func credentialsUpdated(_ credentials:Creds) async
    func invalidCredentials()


}
@available(macOS, deprecated: 11)
class TokenManager:DSQueryable {


    struct UserAccountInfo {
        var fullName:String?
        var firstName:String?
        var lastName:String?
        var username:String?
        var fullUsername:String?
        var groups:Array<String>?
        var alias:String?
        var kerberosPrincipalName:String?
        var uid:String?
    }
    enum ParseHintsResult:Error {
        case error(String)
    }
    enum ProcessTokenResult:Error {
        case error(String)
        case invalidCredentials
    }
    enum CalculateUserAccountInfoResult {
        case success(UserAccountInfo)
        case error(String)
    }

    var feedbackDelegate:TokenManagerFeedbackDelegate?
    let defaults = DefaultsOverride.standard
    private var oidcLocal:OIDCLite?
    func oidc() async throws -> OIDCLite {
        var scopes: [String]?
        var additionalParameters:[String:String] = [:]

        if let oidcPrivate = oidcLocal {
           try await oidcPrivate.getEndpoints()

            return oidcPrivate
        }
        let clientSecret = DefaultsOverride.standardOverride.string(forKey: PrefKeys.clientSecret.rawValue)


        
        let clientID = DefaultsOverride.standardOverride.string(forKey: PrefKeys.clientID.rawValue)

        let resource = DefaultsOverride.standardOverride.string(forKey: PrefKeys.resource.rawValue)

        
        if let scopesRaw = DefaultsOverride.standardOverride.string(forKey: PrefKeys.scopes.rawValue) {
            scopes = scopesRaw.components(separatedBy: " ")
        }

        //
        if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldSetGoogleAccessTypeToOffline.rawValue) == true {
            TCSLogWithMark("setting google override")
            additionalParameters["access_type"]="offline"
        }
        
        if let domain=DefaultsOverride.standardOverride.string(forKey: PrefKeys.googleHostDomain.rawValue), domain.isEmpty==false
        {
            additionalParameters["hd"]=domain

        }
        let oidcLite = OIDCLite(discoveryURL: DefaultsOverride.standardOverride.string(forKey: PrefKeys.discoveryURL.rawValue) ?? "NONE", clientID: clientID ?? "NONE", clientSecret: clientSecret, redirectURI: DefaultsOverride.standardOverride.string(forKey: PrefKeys.redirectURI.rawValue), scopes: scopes, additionalParameters:additionalParameters.count==0 ? nil:additionalParameters, resource: resource,         debugLogging: DefaultsOverride.standardOverride.bool(forKey: "showDebug"))
        try await oidcLite.getEndpoints()
        oidcLocal = oidcLite
        return oidcLite


    }

    static func saveTokensToKeychain(creds:Creds, keychainPassword:String) -> Bool {
        let keychainUtil = KeychainUtil()

        if let password = creds.password, password.count>0{
            TCSLogWithMark("Saving cloud password")

            TCSLogWithMark()
            if keychainUtil.updatePassword(serviceName: PrefKeys.password.rawValue,accountName:PrefKeys.password.rawValue, pass: password, keychainPassword:keychainPassword) == false {
                TCSLogErrorWithMark("Error Updating password")

                return false
            }
            KeychainUtil().manageKeychainPasswordsInternet(newPassword: password)


        }

        if let accessToken = creds.accessToken, accessToken.count>0{
            TCSLogWithMark("Saving Access Token")

            if  keychainUtil.updatePassword(serviceName: "xcreds ".appending(PrefKeys.accessToken.rawValue),accountName:PrefKeys.accessToken.rawValue, pass: accessToken, keychainPassword:keychainPassword) == false {
                TCSLogErrorWithMark("Error Updating Access Token")

                return false
            }

        }
        if let idToken = creds.idToken, idToken.count>0{
            TCSLogWithMark("Saving idToken Token")

            if keychainUtil.updatePassword(serviceName: "xcreds ".appending(PrefKeys.idToken.rawValue),accountName:PrefKeys.idToken.rawValue, pass: idToken, keychainPassword:keychainPassword) == false {
                TCSLogErrorWithMark("Error Updating idToken Token")

                return false
            }
        }


        if let refreshToken = creds.refreshToken, refreshToken.count>0 {
            TCSLogWithMark("Saving refresh Token")

            if keychainUtil.updatePassword(serviceName: "xcreds ".appending(PrefKeys.refreshToken.rawValue),accountName:PrefKeys.refreshToken.rawValue, pass: refreshToken, keychainPassword:keychainPassword) == false {
                TCSLogErrorWithMark("Error Updating refreshToken Token")

                return false
            }
        }



        return true
    }

    func tokenEndpoint() async throws -> String? {

        let prefTokenEndpoint = DefaultsOverride.standardOverride.string(forKey: PrefKeys.tokenEndpoint.rawValue)
        if  prefTokenEndpoint != nil {
            return prefTokenEndpoint
        }


        if let tokenEndpoint = try await oidc().OIDCTokenEndpoint {
            return tokenEndpoint
        }
        return nil
    }
    func getNewAccessToken()   {
        Task{
            do {
                //just care if we throw
                let _ = try await getTokens()

            }
            catch let error as OIDCLiteError {
                switch error {
                case .unableToFindCode:
                    break
                case .unableToLoadEndpoint:
                    break
                case .unableToParseEndpoint:
                    break
                case .tokenError(_):
                    break
                case .authFailure(_):
                    break
                }

            }
        }
    }
    func getTokens() async throws -> Creds? {

        TCSLogWithMark()

        let keychainUtil = KeychainUtil()
        TCSLogWithMark()

        let clientID = defaults.string(forKey: PrefKeys.clientID.rawValue)
        let localCredFromKeychain =  keychainUtil.findPassword(serviceName: PrefKeys.password.rawValue,accountName:PrefKeys.password.rawValue)

        TCSLogWithMark()
        //ropg
        if
            let localCredFromKeychain = localCredFromKeychain,
            DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldUseROPGForPasswordChangeChecking.rawValue) == true{
            TCSLogWithMark("Checking credentials using ROPG")
            guard let oidcUsername = currOidcUsername() else {
                throw ProcessTokenResult.error("no username for oidc config")
            }
            let shouldUseBasicAuthWithROPG = DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldUseBasicAuthWithROPG.rawValue)

            var overrrideErrorArray = [String]()
            let ropgResponseValue = DefaultsOverride.standardOverride.string(forKey: PrefKeys.ropgResponseValue.rawValue)


            if let ropgResponseValue = ropgResponseValue {
                overrrideErrorArray.append(ropgResponseValue)
                TCSLogWithMark("ropgResponseValue: \(ropgResponseValue)")

            }
            else if let ropgResponseValueArray = DefaultsOverride.standardOverride.array(forKey: PrefKeys.ropgResponseValue.rawValue) as? [String] {
                overrrideErrorArray.append(contentsOf: ropgResponseValueArray)
            }

            let tokenResponse = try await oidc().requestTokenWithROPG(username: oidcUsername, password: localCredFromKeychain.password, basicAuth: shouldUseBasicAuthWithROPG, overrideErrors: overrrideErrorArray)

            TCSLogWithMark("ROPG successful. Returning credentials for tokenInfo")

            if let tokenResponse = tokenResponse {
                return Creds(password: localCredFromKeychain.password, tokens:tokenResponse )
            }
            else {
                TCSLogWithMark("ROPG Matched override so allowing.")
                return Creds(accessToken: nil, idToken: nil, refreshToken: nil, password: nil, jsonDict: [:])
            }
        } //use the refresh token
        else if let refreshTokenFromKeychain =  keychainUtil.findPassword(serviceName: "xcreds ".appending(PrefKeys.refreshToken.rawValue),accountName:PrefKeys.refreshToken.rawValue){
            
            let refreshToken = refreshTokenFromKeychain.password

            TCSLogWithMark("Using refresh token")
            let tokenInfo = try await oidc().refreshTokens(refreshToken)
            TCSLogWithMark("Got tokens")
            
            if tokenInfo.accessToken == nil || tokenInfo.accessToken?.count==0{
                return nil

            }

            return Creds(password: localCredFromKeychain?.password, tokens: tokenInfo)

        } // nothing. let delegate know
        else if DefaultsOverride.standardOverride.value(forKey: PrefKeys.discoveryURL.rawValue) == nil {

            throw ProcessTokenResult.error("no discovery URL defined")

         }
        else {
            TCSLogWithMark("clientID or refreshToken blank, or not foud it keychain. clientid: \(clientID ?? "empty")")
            throw ProcessTokenResult.error("no refresh token")

        }
    }
    func currOidcUsername() -> String?{
        let currentUser = PasswordUtils.getCurrentConsoleUserRecord()

        if let userNames = try? currentUser?.values(forAttribute: "dsAttrTypeNative:_xcreds_oidc_full_username") as? [String], userNames.count>0, let username = userNames.first
        {
            return username
        }
        else if let oidcUsernamePrefs = UserDefaults.standard.string(forKey:"_xcreds_oidc_full_username" ), oidcUsernamePrefs.isEmpty == false {
            return oidcUsernamePrefs

        }
        return nil
    }
    func idTokenData(jwtString:String) throws -> Data {
        let array = jwtString.components(separatedBy: ".")

        if array.count != 3 {
            TCSLogErrorWithMark("idToken is invalid")
            throw ProcessTokenResult.error("The identity token is incorrect length.")
            //            mechanismDelegate.denyLogin(message:"The identity token is incorrect length.")
        }
        let body = array[1]
        TCSLogWithMark("base64 encoded IDToken: \(body)");
        guard let data = base64UrlDecode(value:body ) else {
            TCSLogErrorWithMark("error decoding id token base64")
            throw ProcessTokenResult.error("The identity token could not be decoded from base64.")
        }
        return data

    }
    private func resolveUserInfo(creds:Creds, inTokenInfo:Dictionary<String, Any>) async -> (Dictionary<String, Any>)  {
        if let altUserEndpointURLString = UserDefaults.standard.string(forKey: PrefKeys.altUserEndpointURL.rawValue),
           let altUserEndpointURL = URL(string: altUserEndpointURLString){
            TCSLogWithMark("altUserEndpointURLString defined.")

                guard let accessToken = creds.accessToken else {
                    TCSLogWithMark("No access token so returning unchanged tokenInfo.")
                    return inTokenInfo
                }
                var req = URLRequest(url: altUserEndpointURL)
                req.allHTTPHeaderFields = [
                    "Authorization": "Bearer \(accessToken)"
                ]
            
                req.httpMethod = "GET"
            
                TCSLogWithMark("sending request to find alt Token Info.")
            do {
                let (data, response) = try await URLSession.shared.data(for: req)
                if let response = response as? HTTPURLResponse, response.statusCode<299 ,
                   let updatedIdToken = try? JSONSerialization.jsonObject(with: data, options: .mutableContainers) as? [String: Any]{
                    TCSLogWithMark("got updatedIdToken: \(updatedIdToken.debugDescription)")
                    TCSLogWithMark("merging into : \(inTokenInfo)")
                    
                    
                    let updatedIdTokenInfo = inTokenInfo.merging(updatedIdToken) { (_, new) in new }
                    
                    return updatedIdTokenInfo
                }
                else {
                    TCSLogWithMark("issue getting altTokenInfo: \(response.debugDescription)")
                    return inTokenInfo
                    
                }
            }
            catch{
                TCSLogWithMark("issue calling URLSession.")
                return inTokenInfo

            }
            
            
        }
        else {
            TCSLogWithMark("no altUserEndpointURLString defined.")
            return inTokenInfo
        }
    }
    func tokenInfo(fromCredentials credentials:Creds) async throws  -> Dictionary<String, Any>? {
        //if we have tokens, that means that authentication was successful.

        guard let idToken = credentials.idToken else {
            TCSLogErrorWithMark("invalid idToken")
            throw ProcessTokenResult.error("invalid idToken")
        }

        let data = try idTokenData(jwtString: idToken)
        if let decodedTokenString = String(data: data, encoding: .utf8) {
            TCSLogWithMark("IDToken:\(decodedTokenString)")
        }

        let decoder = JSONDecoder()
        var idTokenObject:IDToken
        do {
            idTokenObject = try decoder.decode(IDToken.self, from: data)

        }
        catch {
            TCSLogErrorWithMark("error decoding idtoken::")
            TCSLogErrorWithMark("Token:\(data)")
            throw ProcessTokenResult.error("The identity token could not be decoded from json")
        }

        let idTokenInfo = jwtDecode(value: idToken)  //dictionary for mapping
        guard var idTokenInfo = idTokenInfo else {
            throw ProcessTokenResult.error("No idTokenInfo found")

            //            mechanismDelegate.denyLogin(message:"No idTokenInfo found.")
            //            return
        }

        idTokenInfo["idToken"]=idTokenObject
        idTokenInfo = await resolveUserInfo(creds: credentials, inTokenInfo: idTokenInfo)

        return idTokenInfo
    }
    @MainActor func findUserAndUpdatePassword(idTokenInfo:Dictionary<String, Any>,newPassword:String) -> SelectLocalAccountWindowController.VerifyLocalCredentialsResult?{

        TCSLogWithMark()
        guard let subValue = idTokenInfo["sub"] as? String, let issuerValue = idTokenInfo["iss"] as? String else {
            TCSLogWithMark("no sub or iss")

            return nil
        }

        
        
        TCSLogWithMark("getting users")
        let nonSystemUsers = try? getAllNonSystemUsers()
        let existingUser = try? getUserRecord(sub: subValue, iss: issuerValue)
        let shouldPromptForMigration = DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldPromptForMigration.rawValue)

        
        var availablePrecreatedUser:ODRecord?
        if DefaultsOverride.standard.bool(forKey: PrefKeys.precreateUserAccounts.rawValue)==true, var nonSystemUsers = nonSystemUsers, let prefix = DefaultsOverride.standard.string(forKey: PrefKeys.precreateUserPrefix.rawValue){
            
            TCSLogWithMark("checking for available precreate user.")

            nonSystemUsers = nonSystemUsers.sorted { one, two in
                one.recordName < two.recordName
            }
            for user in nonSystemUsers {
//                issValue = try? record.values(forAttribute: "dsAttrTypeNative:_xcreds_oidc_iss") as? [String] else
                if user.recordName.hasPrefix(prefix) {
                    
                    if let _ = try? user.values(forAttribute: "dsAttrTypeNative:_xcreds_oidc_iss") {
                        TCSLogWithMark("existing user.")

                    }
                    else {
                        TCSLogWithMark("found precreate user.")
                        
                        availablePrecreatedUser=user
                        break
                    }
                }
            }
            
        }
        if shouldPromptForMigration == false {
            TCSLogWithMark("not prompting for migration")

        }
        if  let existingUser = existingUser, let odUsername = existingUser.recordName  {
            TCSLogWithMark("prior local user found. using.")

            return .successful(odUsername,nil)
        }
        else if let availablePrecreatedUser = availablePrecreatedUser, let odUsername = availablePrecreatedUser.recordName{
            
            TCSLogWithMark("getting password for precreate user")
            var defaultKeychain: SecKeychain? = nil
            SecKeychainCopyDefault(&defaultKeychain)

            
            var systemKeychain: SecKeychain?
            TCSLogWithMark("opening system keychain")

            var status = SecKeychainOpen("/Library/Keychains/System.keychain", &systemKeychain)
            
            
            if status != 0 {
                TCSLogWithMark("open keychain error: \(status)")
            }
            TCSLogWithMark("setting default to system keychain")

            status = SecKeychainSetDefault(systemKeychain)
//            defer{
//                let _ = SecKeychainSetDefault(defaultKeychain)
//
//            }
                
            TCSLogWithMark("doing the password change")

            if let precreatedUserAccountPassword = KeychainUtil().findPassword(serviceName: "xcreds", accountName: "precreated_password", keychain: systemKeychain) {
                
                TCSLogWithMark("found precreated user.")
                do {
                    TCSLogWithMark("changing password.")

                    try availablePrecreatedUser.changePassword(precreatedUserAccountPassword.password, toPassword: newPassword)
                    TCSLogWithMark("password set.")

                }
                catch {
                    TCSLogWithMark("error setting password for precreated user.")
                    return .error("error setting password for precreated user")
                    
                }
                return .successful(odUsername,precreatedUserAccountPassword.password)
            }
            else {
                TCSLogWithMark("no precreated account password found, creating new account")
                return .createNewAccount

            }
        }
        
        else if let nonSystemUsers = nonSystemUsers, nonSystemUsers.count>0, shouldPromptForMigration == true {

            TCSLogWithMark("Preference set to prompt for migration and there are existing users, so prompting")


            return SelectLocalAccountWindowController.selectLocalAccountAndUpdate(newPassword: newPassword)
        }
        return .createNewAccount
    }
    func setupUserAccountInfo(idTokenInfo:Dictionary<String, Any>)  -> CalculateUserAccountInfoResult {

        TCSLogWithMark()
        var userAccountInfo = UserAccountInfo()
//        guard let idTokenObject = idTokenInfo["idToken"] as? IDToken else {
//            return .error("invalid token object")
//
//        }
        let defaultsUsername = DefaultsOverride.standardOverride.string(forKey: PrefKeys.username.rawValue)

        // username static map
        if let defaultsUsername = defaultsUsername, defaultsUsername.count>0 {
            userAccountInfo.username = defaultsUsername
        }
        else if let mapKey = DefaultsOverride.standardOverride.object(forKey: PrefKeys.mapUserName.rawValue)  as? String, mapKey.count>0, let mapValue = idTokenInfo[mapKey] as? String, let leftSide = mapValue.components(separatedBy: "@").first, leftSide.count>0{

            TCSLogWithMark()
            userAccountInfo.username = leftSide.replacingOccurrences(of: " ", with: "_").stripped
            TCSLogWithMark("mapped username found: \(mapValue) clean version:\(userAccountInfo.username ?? "nil")")
        }
        else {
            TCSLogWithMark()
            var emailString:String

            if let email = idTokenInfo["email"] as? String, email.count>0  {
                emailString=email.lowercased()
            }
            else if let uniqueName=idTokenInfo["unique_name"] as? String, uniqueName.count>0 {
                emailString=uniqueName
            }

            else {
                guard let idTokenObject = idTokenInfo["idToken"] as? IDToken else {
                    return .error("invalid token object")

                }
                TCSLogWithMark("no username found. Using sub.")
                emailString=idTokenObject.sub
            }
            guard let tUsername = emailString.components(separatedBy: "@").first?.lowercased() else {
                TCSLogErrorWithMark("email address invalid")

                return .error("The email address from the identity token is invalid")

            }
            TCSLogWithMark("username found: \(tUsername)")
            userAccountInfo.username = tUsername
        }

        if let mapKey = DefaultsOverride.standardOverride.object(forKey: PrefKeys.mapFullUserName.rawValue)  as? String, mapKey.count>0, let mapValue = idTokenInfo[mapKey] as? String {
            TCSLogWithMark("setting fullUsername to \(mapValue)")
            userAccountInfo.fullUsername = mapValue
            
        }

        else if let email = idTokenInfo["email"] as? String {
            TCSLogWithMark()
            userAccountInfo.fullUsername = email.lowercased()

        }
        else if let mapValue = idTokenInfo["upn"] as? String {
            TCSLogWithMark()
            userAccountInfo.fullUsername = mapValue

        }

            

        //kerberos principal name

        //mapKerberosPrincipalName

        if let mapKey = DefaultsOverride.standardOverride.object(forKey: PrefKeys.mapKerberosPrincipalName.rawValue)  as? String, mapKey.count>0, let mapValue = idTokenInfo[mapKey] as? String {
            //we have a mapping so use that.
            TCSLogWithMark("mapKerberosPrincipalName name mapped to: \(mapKey)")
            userAccountInfo.kerberosPrincipalName = mapValue
        }

        if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldUpdateKerberosUserPrincipalADDomain.rawValue) == true,
           let adDomain = DefaultsOverride.standardOverride.string(forKey: PrefKeys.aDDomain.rawValue) {

            if userAccountInfo.kerberosPrincipalName?.uppercased().hasSuffix(adDomain.uppercased())==false{
                TCSLogWithMark("kerberosPrincipalName name does not end with \(adDomain). Updating...")

                let principalNameWithoutDomain = userAccountInfo.kerberosPrincipalName?.split(separator: "@").first ?? ""
                userAccountInfo.kerberosPrincipalName = principalNameWithoutDomain + "@" + adDomain

                TCSLogWithMark("kerberosPrincipalName name is now \(userAccountInfo.kerberosPrincipalName ?? "")")

            }   
        }

        //full name
        TCSLogWithMark("checking map_fullname")

        if let mapKey = DefaultsOverride.standardOverride.object(forKey: PrefKeys.mapFullName.rawValue)  as? String, mapKey.count>0, let mapValue = idTokenInfo[mapKey] as? String {
            //we have a mapping so use that.
            TCSLogWithMark("full name mapped to: \(mapKey)")
            userAccountInfo.fullName = mapValue

        }

        else if let firstName = idTokenInfo["given_name"] as? String, let lastName = idTokenInfo["family_name"] as? String {
            TCSLogWithMark("firstName: \(firstName)")
            TCSLogWithMark("lastName: \(lastName)")
            userAccountInfo.fullName = "\(firstName) \(lastName)"

        }


        //first name
        if let mapKey = DefaultsOverride.standardOverride.object(forKey: PrefKeys.mapFirstName.rawValue)  as? String, mapKey.count>0, let mapValue = idTokenInfo[mapKey] as? String {
            //we have a mapping for username, so use that.
            TCSLogWithMark("first name mapped to: \(mapKey)")
            userAccountInfo.firstName = mapValue
        }

        else if let given_name = idTokenInfo["given_name"] as? String {
            TCSLogWithMark("firstName from token: \(given_name)")
            userAccountInfo.firstName = given_name

        }
        //last name
        TCSLogWithMark("checking map_lastname")

        if let mapKey = DefaultsOverride.standardOverride.object(forKey: PrefKeys.mapLastName.rawValue)  as? String, mapKey.count>0, let mapValue = idTokenInfo[mapKey] as? String {
            //we have a mapping for lastName, so use that.
            TCSLogWithMark("last name mapped to: \(mapKey)")
            userAccountInfo.lastName = mapValue
        }

        else if let familyName = idTokenInfo["family_name"] as? String {
            TCSLogWithMark("lastName from token: \(familyName)")
            userAccountInfo.lastName = familyName

        }
        //groups
        if let mapValue = idTokenInfo["groups"] as? Array<String> {
            TCSLogWithMark("setting groups: \(mapValue)")
            userAccountInfo.groups = mapValue
        }
        else {

            TCSLogWithMark("No groups found")
        }

        let aliasClaim = DefaultsOverride.standardOverride.string(forKey: PrefKeys.aliasName.rawValue)
        if let aliasClaim = aliasClaim, let aliasClaimValue = idTokenInfo[aliasClaim] as? String {
            TCSLogWithMark("found alias claim: \(aliasClaim):\(aliasClaimValue)")

            userAccountInfo.alias = aliasClaimValue
        }
        else {
            TCSLogWithMark("no alias claim: \(aliasClaim ?? "none")")
        }

        //uid
        let mapUID = DefaultsOverride.standardOverride.string(forKey: PrefKeys.mapUID.rawValue)

        if let mapUID = mapUID, let uid = idTokenInfo[mapUID] as? String {
            if let mapValueInt = Int(uid), mapValueInt > 499 {
                TCSLogWithMark("setting uid: \(uid)")
                userAccountInfo.uid = uid
            }
            else {
                TCSLogWithMark("invalid uid mapping value")
            }

        }
        else {
            TCSLogWithMark("No uid mapping")
        }

        return .success(userAccountInfo)

    }

}
// MARK: OIDC Lite Delegate Functions
@available(macOS, deprecated: 11)
extension TokenManager {

    func ropgSuccess(errorMessage: String) {
        TCSLogWithMark("ropgSuccess: \(errorMessage)")
        feedbackDelegate?.tokenError(errorMessage)

    }


    func authFailure(message: String) {
        XCredsAudit().auditError(message)
        TCSLogWithMark("authFailure: \(message)")
        feedbackDelegate?.tokenError(message)
    }

    func tokenResponse(tokens: OIDCLite.TokenResponse) async {

        TCSLogWithMark("======== tokenResponse =========")
            let googleAuth = DefaultsOverride.standardOverride.bool(forKey: PrefKeys.shouldSetGoogleAccessTypeToOffline.rawValue)


            let xcredCreds = Creds(password: nil, tokens: tokens)

            if xcredCreds.hasAccessAndRefresh() {
                TCSLogWithMark("Found access and refresh token")

            }
            if googleAuth {
                TCSLogWithMark("Found google auth")

            }
            if xcredCreds.hasAccess() {
                TCSLogWithMark("found access token")

            }
            if googleAuth && xcredCreds.hasAccess() {
                TCSLogWithMark("Found google auth and access token")

            }

            if xcredCreds.hasAccessAndRefresh() || (googleAuth && xcredCreds.hasAccess()) {
                XCredsAudit().refreshTokenUpdated(true)
                await self.feedbackDelegate?.credentialsUpdated(xcredCreds)
            }
//            else if let dict = tokens.jsonDict, let error = dict["error"] as? String, error == ropgResponseValue ?? "interaction_required" {
//                TCSLogWithMark("ropgResponseValue matched to \(error)")
//                XCredsAudit().refreshTokenUpdated(true)
//
//                self.feedbackDelegate?.credentialsUpdated(xcredCreds)
//            }
            else if let dict = tokens.jsonDict, let error = dict["error"] as? String, error == "invalid_grant" {
                TCSLogWithMark("invalid grant, so password wrong: \(error)")
                XCredsAudit().auditError(error)

                self.feedbackDelegate?.invalidCredentials()
            }
            else {
                let err = "error gettings tokens: jsonDict:\(String(describing: tokens.jsonDict?.debugDescription))"

                self.feedbackDelegate?.tokenError(err)
            }

        
    }
}

