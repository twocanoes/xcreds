//
//  DateHelper.swift
//  XCredsLoginPlugin
//
//  Created by Timothy Perfitt on 12/13/26.
//

import Cocoa

class DateHelper {

    
    enum DateHelperError:Error{
        case InvalidInput
    }
    
    static func shouldPrecreateUsers() -> Bool {
        
        let precreateLimitFrom = DefaultsOverride.standardOverride.integer(forKey: PrefKeys.precreateLimitFrom.rawValue)
        
        let precreateLimitTo = DefaultsOverride.standardOverride.integer(forKey: PrefKeys.precreateLimitTo.rawValue)
        
        let precreateDays:Array<Bool> = DefaultsOverride.standardOverride.array(forKey: PrefKeys.precreateDays.rawValue) as? Array<Bool> ?? [true,true,true,true,true,true,true]
        let precreateUserCount = DefaultsOverride.standard.integer(forKey:PrefKeys.precreateUserCount.rawValue)
        let namePrefix = DefaultsOverride.standard.string(forKey:PrefKeys.precreateUserPrefix.rawValue) ?? "xcuser"

        let availablePrecreated = PasswordUtils().availablePrecreatedAccounts(prefix: namePrefix)

        
        if DefaultsOverride.standardOverride.bool(forKey: PrefKeys.precreateUsersEnabled.rawValue)==false {

            return false
        }
        TCSLogWithMark("availablePrecreated: \(availablePrecreated)")

        if availablePrecreated.count >= precreateUserCount {
            TCSLogWithMark("no need to precreate users, we have enough")
            if let currentAppState = try? XCredsAppState().currentAppState(), currentAppState.precreateUserActivate==true {
                TCSLogWithMark("Setting app state to not force pre create users")
                var updatedAppState = currentAppState
                updatedAppState.precreateUserActivate=false
                do {
                    try XCredsAppState().updateAppState(appState: updatedAppState)
                }
                catch{
                    TCSLogWithMark("error updating state:\(error)")
                }
            }
            return false
        }

        if let currentAppState = try? XCredsAppState().currentAppState(), currentAppState.precreateUserActivate==true {
            TCSLogWithMark("forcing precreating off accounts")

            return true
        }
        TCSLogWithMark("settings set to create")
        
        
        do {
            TCSLogWithMark("checking time and date: \(precreateLimitFrom) \(precreateLimitTo) \(precreateDays.debugDescription)")
            if try DateHelper().checkWithin(limitFromValue: precreateLimitFrom, limitToValue: precreateLimitTo, limitDays: precreateDays) == true {
                TCSLogWithMark("We are within times to precreate accounts. Starting....")
                
                
                if availablePrecreated.count < precreateUserCount {
                    TCSLogWithMark("need to create accounts. Trying...")
                    
                    return true
                }
            }
            else {
                TCSLogWithMark("Not within times to check for precreating accounts")
            }
        }
        catch {
            TCSLogErrorWithMark("Precreate user check failed. Invalid preferences. Check from, to and days")
        }
        
        return false

    }
    
    private func checkWithin(limitFromValue:Int, limitToValue:Int, limitDays:Array<Bool>=[true,true,true,true,true,true,true]) throws -> Bool{
        
        if limitDays.count != 7 {
            throw DateHelperError.InvalidInput
        }
        let now = NSDate()
        var fromValue=limitFromValue
        var toValue = limitToValue
        let calendar = NSCalendar(calendarIdentifier: .gregorian)
        guard let calendar = calendar else {
            throw DateHelperError.InvalidInput
        }
        let components = calendar.components([.year,.month,.day,.hour,.weekday], from: now as Date)
        guard let weekday1=components.weekday else {
            throw DateHelperError.InvalidInput

        }
        let weekday = weekday1-1;
        var opposite = false
        
        guard let currentHour = components.hour else {
            return false
        }
        
        
        if limitDays[weekday]==true{
            if (fromValue > toValue) {
                opposite=true;
                let saveValue=fromValue;
                fromValue=toValue;
                toValue=saveValue;
                
            }
            if (currentHour>=fromValue && currentHour<toValue) {
                if (opposite==false) {
                    return true;
                }
                else {
                    return false;
                }
                
            }
            else {
                if (opposite==false) {
                    return false;
                }
                else
                {
                    return true;
                }
            }
            
        }
        return false
    }
}
