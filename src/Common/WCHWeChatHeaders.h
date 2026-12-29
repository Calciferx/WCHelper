#ifndef WCHWeChatHeaders_h
#define WCHWeChatHeaders_h

#import <Foundation/Foundation.h>
#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#endif

#pragma mark - Context & Services

@interface MMServiceCenter : NSObject
- (id)getService:(Class)serviceClass;
@end

@interface MMContext : NSObject
+ (instancetype)currentContext;
+ (instancetype)activeUserContext;
+ (NSString *)currentUserName;
+ (BOOL)isLoggedIn;
- (id)getService:(Class)serviceClass;
- (MMServiceCenter *)serviceCenter;
@end

#pragma mark - Contacts

@interface CBaseContact : NSObject
@property (nonatomic, copy) NSString *m_nsUsrName;
@property (nonatomic, copy) NSString *m_nsNickName;
@property (nonatomic, copy) NSString *m_nsRemark;
- (NSString *)getContactDisplayName;
@end

@interface CContact : CBaseContact
@property (nonatomic, strong) NSString *m_nsLabelIDList;
- (NSArray *)getLabelIDList;
@end

@interface ContactTagMgr : NSObject
- (NSArray<NSString *> *)getAllLabelName;
- (NSArray<NSString *> *)getLabelsNameForContact:(CContact *)contact;
- (NSArray<NSString *> *)getContactsForTagName:(NSString *)tagName;
- (NSArray<NSString *> *)arrIdListToTagNames:(NSArray *)idList;
@end

@interface CContactMgr : NSObject
- (CContact *)getContactByName:(NSString *)usrName;
- (CContact *)getSelfContact;
@end

#pragma mark - Messaging & Anti-Revoke

@interface CMessageWrap : NSObject
@property (nonatomic, assign) long long m_n64MesSvrID;
@property (nonatomic, strong) NSString *m_nsFromUsr;
@property (nonatomic, strong) NSString *m_nsToUsr;
@property (nonatomic, assign) unsigned int m_uiMessageType;
@property (nonatomic, strong) NSString *m_nsContent;
@property (nonatomic, assign) unsigned int m_uiStatus;
@property (nonatomic, assign) unsigned int m_uiCreateTime;
- (instancetype)initWithMsgType:(long long)msgType;
@end

@interface CMessageMgr : NSObject
- (CMessageWrap *)GetMsg:(NSString *)chatName n64SvrID:(long long)svrID;
- (void)AddLocalMsg:(NSString *)session
            MsgWrap:(CMessageWrap *)msgWrap
            fixTime:(BOOL)fixTime
 NewMsgArriveNotify:(BOOL)notify;
@end

@interface MessageRevokeMgr : NSObject
- (void)onRevokeMsg:(CMessageWrap *)msgWrap;
@end

#pragma mark - Typing Status

@interface TypingController : NSObject
- (BOOL)IsNeedTyping;
- (BOOL)sendChatStatusInternal:(unsigned int)status;
- (void)trySendTyping:(int)status;
- (void)trySendClearTyping;
@end

#pragma mark - Moments (Timeline)

@interface WCAppInfo : NSObject
@property (nonatomic, strong) NSString *appID;
@property (nonatomic, strong) NSString *appName;
@property (nonatomic, strong) NSString *fromUrl;
@end

@interface WCWeAppInfo : NSObject
@property (nonatomic, strong) NSString *appUserName;
@property (nonatomic, strong) NSString *pagePath;
@end

@interface WCAppMsgShareInfo : NSObject
@property (nonatomic, copy) NSString *digest;
@end

@interface WCFinderShareToMomentsItem : NSObject
@property (nonatomic, copy) NSString *nickname;
@property (nonatomic, copy) NSString *username;
@property (nonatomic, copy) NSString *bizNickname;
@property (nonatomic, copy) NSString *bizUsername;
@property (nonatomic, copy) NSString *desc;
@property (nonatomic, copy) NSString *finderForwardSource;
- (NSString *)nicknameForDisplay;
- (NSString *)getTimelineDesc;
@end

@interface WCFinderShareItemContainer : NSObject
- (NSString *)momentsDesc;
- (NSString *)momentsSourceText;
@end

@interface WCContentItem : NSObject
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *desc;
@property (nonatomic, strong) NSString *linkUrl;
@property (nonatomic, strong) NSString *linkUrl2;
@property (nonatomic, assign) int type;
@property (nonatomic, strong) NSString *username;
@property (nonatomic, strong) NSString *nickname;
@property (nonatomic, strong) WCAppMsgShareInfo *appMsgShareInfo;
@property (nonatomic, strong) WCFinderShareToMomentsItem *finderShareToMomentsItem;
@property (nonatomic, strong) WCFinderShareItemContainer *finderShareItem;
@end

@interface WCAdvertiseInfo : NSObject
@property (nonatomic, strong) NSString *adDescription;
@property (nonatomic, strong) NSString *adUserNickName;
@end

@interface WCDataItem : NSObject
@property (nonatomic, strong) NSString *tid;
@property (nonatomic, strong) NSString *username;
@property (nonatomic, strong) NSString *nickname;
@property (nonatomic, strong) NSString *contentDesc;
@property (nonatomic, strong) NSString *sourceUrl;
@property (nonatomic, strong) NSString *sourceUrl2;
@property (nonatomic, strong) NSString *shareOriginUrl;
@property (nonatomic, strong) NSString *shareOpenUrl;
@property (nonatomic, strong) NSString *publicUserName;
@property (nonatomic, strong) NSString *sourceUserName;
@property (nonatomic, strong) NSString *sourceNickName;
@property (nonatomic, strong) WCContentItem *contentObj;
@property (nonatomic, strong) WCAppInfo *appInfo;
@property (nonatomic, strong) WCWeAppInfo *weappInfo;
@property (nonatomic, strong) WCAdvertiseInfo *advertiseInfo;
@property (nonatomic, strong) WCAdvertiseInfo *atFriendAdvertiseInfo;
@property (nonatomic, assign) BOOL isNewDataSeparator;
@property (nonatomic, assign) BOOL isEarlierContentTipsItem;
@property (nonatomic, assign) BOOL isWeiShang;
- (BOOL)isAd;
- (BOOL)isMine;
- (NSString *)getBrandSourceLabelText;
@end

@interface WCFacade : NSObject
- (BOOL)filterTimelineItem:(WCDataItem *)item;
- (void)reloadTimelineDataItems;
- (void)reinitTimelineDataItems;
@end

@interface WCTimelineMgr : NSObject
- (void)onFirstPageUpdated:(unsigned long long)arg1
               dataChanged:(BOOL)arg2
                     datas:(id)datas
                   adDatas:(id)adDatas
               changedTime:(unsigned int)changedTime
                   feedIds:(id)feedIds
                 feedFlags:(id)feedFlags
                   wsInfos:(id)wsInfos;
- (void)onNextPageUpdated:(unsigned long long)arg1
                    datas:(id)datas
                  adDatas:(id)adDatas
              changedTime:(unsigned int)changedTime
                  wsInfos:(id)wsInfos;
- (void)onPrePageUpdated:(unsigned long long)arg1
                   datas:(id)datas
                 adDatas:(id)adDatas
             changedTime:(unsigned int)changedTime
                 wsInfos:(id)wsInfos;
- (void)onAdPullWithAdDatas:(id)adDatas;
- (void)updateAdvertiseDataList:(id)adDatas;
@end

#pragma mark - Settings UI

@interface WCTableViewCellManager : NSObject
+ (id)normalCellForSel:(SEL)sel target:(id)target title:(NSString *)title rightValue:(NSString *)rightValue;
+ (id)normalCellForSel:(SEL)sel target:(id)target title:(NSString *)title;
@end

@interface WCTableViewSectionManager : NSObject
+ (id)defaultSection;
- (void)addCell:(id)cell;
@end

@interface WCTableViewManager : NSObject
- (void)insertSection:(WCTableViewSectionManager *)section At:(unsigned int)index;
- (void)addSection:(WCTableViewSectionManager *)section;
- (void)reloadTableView;
@end

#if TARGET_OS_IPHONE
@interface NewSettingViewController : UIViewController
- (void)reloadTableData;
@end
#endif

#endif /* WCHWeChatHeaders_h */
