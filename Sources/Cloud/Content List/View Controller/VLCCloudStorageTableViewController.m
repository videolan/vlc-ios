/*****************************************************************************
 * VLCCloudStorageTableViewController.m
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2013-2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Felix Paul Kühne <fkuehne # videolan.org>
 *          Fabio Ritrovato <sephiroth87 # videolan.org>
 *          Carola Nitz <nitz.carola # googlemail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCCloudStorageTableViewController.h"
#import "VLCCloudStorageTableViewCell.h"
#import "VLCProgressView.h"
#import "VLC-Swift.h"

typedef NS_ENUM(NSInteger, VLCToolbarStyle) {
    VLCToolbarStyleNone,
    VLCToolbarStyleProgress,
    VLCToolbarStyleNumOfFiles
};

@interface VLCCloudStorageTableViewController()
{
    UIStackView *_toolbarContainer;
    UIView *_progressViewSeperator;
    VLCProgressView *_progressView;
    UIRefreshControl *_refreshControl;
    UIBarButtonItem *_logoutButton;
    NSString *_initialPath;
}

@end

@implementation VLCCloudStorageTableViewController

- (void)viewDidLoad
{
    [super viewDidLoad];

    _authorizationInProgress = NO;
    ColorPalette *colors = PresentationTheme.current.colors;

    self.modalPresentationStyle = UIModalPresentationFormSheet;

    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    
    UIBarButtonItem *backButton = [[UIBarButtonItem alloc] initWithTitle:NSLocalizedString(@"BUTTON_BACK", nil) style:UIBarButtonItemStylePlain target:self action:@selector(goBack)];
    if (@available(iOS 26.0, *)) {
        UIImageSymbolConfiguration *symbolConfig = [UIImageSymbolConfiguration configurationWithWeight:UIImageSymbolWeightSemibold];
        backButton.image = [UIImage systemImageNamed:@("chevron.backward") withConfiguration:symbolConfig];
    }
    self.navigationItem.leftBarButtonItem = backButton;

    _logoutButton = [[UIBarButtonItem alloc] initWithTitle:NSLocalizedString(@"BUTTON_LOGOUT", "") style:UIBarButtonItemStylePlain target:self action:@selector(logout)];

    [self.loginButton setTitle:NSLocalizedString(@"DROPBOX_LOGIN", nil) forState:UIControlStateNormal];
    [self.loginButton setTitleColor:colors.orangeUI forState:UIControlStateNormal];

    NSNotificationCenter *notificationCenter = [NSNotificationCenter defaultCenter];
    [notificationCenter addObserver:self selector:@selector(updateForTheme) name:kVLCThemeDidChangeNotification object:nil];
    [notificationCenter addObserver:self selector:@selector(updateForSizing) name:UIContentSizeCategoryDidChangeNotification object:nil];

    _refreshControl = [[UIRefreshControl alloc] init];
    [_refreshControl addTarget:self action:@selector(handleRefresh) forControlEvents:UIControlEventValueChanged];

    self.tableView.rowHeight = [VLCCloudStorageTableViewCell heightOfCell];
    
    _toolbarContainer = [[UIStackView alloc] init];
    _toolbarContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _toolbarContainer.axis = UILayoutConstraintAxisVertical;
    _toolbarContainer.alignment = UIStackViewAlignmentFill;
    _toolbarContainer.distribution = UIStackViewDistributionEqualCentering;
    _toolbarContainer.spacing = 4;
    [_toolbarContainer setLayoutMarginsRelativeArrangement:YES];
    [self.view addSubview:_toolbarContainer];
    NSArray *toolbarContainerConstraints;
    NSDirectionalEdgeInsets toolbarEdgeInsets;
    if (@available(iOS 26.0, *)) {
        toolbarEdgeInsets = NSDirectionalEdgeInsetsMake(0, 0, 8, 0);
        toolbarContainerConstraints = @[
            [_toolbarContainer.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
            [_toolbarContainer.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
            [_toolbarContainer.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor]
        ];
    } else {
        toolbarEdgeInsets = NSDirectionalEdgeInsetsMake(4, 0, 0, 0);
        toolbarContainerConstraints = @[
            [_toolbarContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
            [_toolbarContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
            [_toolbarContainer.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor]
        ];
    }
    _toolbarContainer.directionalLayoutMargins = toolbarEdgeInsets;
    [NSLayoutConstraint activateConstraints:toolbarContainerConstraints];

    if (!@available(iOS 26.0, *)) {
        _numberOfFilesLabel = [[UILabel alloc] init];
        _numberOfFilesLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _numberOfFilesLabel.text = [NSString stringWithFormat:NSLocalizedString(@"NUM_OF_FILES", nil), 0];
        _numberOfFilesLabel.textAlignment = NSTextAlignmentCenter;
        [_toolbarContainer addArrangedSubview:_numberOfFilesLabel];
    }

    _sortBarButtonItem = [[UIBarButtonItem alloc] init];
    _sortBarButtonItem.title = [NSString stringWithFormat:NSLocalizedString(@"SORT", nil), 0];
    _sortBarButtonItem.image = [UIImage systemImageNamed:@("arrow.up.arrow.down")];
    _sortBarButtonItem.menu = [self sortMenu];

    _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _activityIndicator.hidesWhenStopped = YES;
    _activityIndicator.translatesAutoresizingMaskIntoConstraints = NO;

    [self.view addSubview:_activityIndicator];

    [self.view addConstraint:[NSLayoutConstraint constraintWithItem:_activityIndicator attribute:NSLayoutAttributeCenterX relatedBy:NSLayoutRelationEqual toItem:self.view attribute:NSLayoutAttributeCenterX multiplier:1.0 constant:0]];
    [self.view addConstraint:[NSLayoutConstraint constraintWithItem:_activityIndicator attribute:NSLayoutAttributeCenterY relatedBy:NSLayoutRelationEqual toItem:self.view attribute:NSLayoutAttributeCenterY multiplier:1.0 constant:0]];

    _progressView = [VLCProgressView new];
    _progressView.tintColor = colors.orangeUI;
    _progressView.translatesAutoresizingMaskIntoConstraints = NO;
    [_toolbarContainer addArrangedSubview:_progressView];
    if (@available(iOS 26.0, *)) {
        UIScrollEdgeElementContainerInteraction *scrollEdgeContainerInteraction = [[UIScrollEdgeElementContainerInteraction alloc] init];
        scrollEdgeContainerInteraction.scrollView = self.tableView;
        scrollEdgeContainerInteraction.edge = UIRectEdgeTop;
        [_toolbarContainer addInteraction:scrollEdgeContainerInteraction];
    } else {
        _progressViewSeperator = [[UIView alloc] init];
        _progressViewSeperator.translatesAutoresizingMaskIntoConstraints = NO;
        [[_progressViewSeperator.heightAnchor constraintEqualToConstant:1.5] setActive:YES];
        [_toolbarContainer addArrangedSubview:_progressViewSeperator];
    }

    [self updateToolbarWithProgress:nil];
    [self updateForTheme];
    
    _initialPath = self.currentPath;
}

- (void)updateForTheme
{
    ColorPalette *colors = PresentationTheme.current.colors;
    self.tableView.separatorColor = colors.background;
    self.tableView.backgroundColor = colors.background;
    self.view.backgroundColor = colors.background;
    _refreshControl.backgroundColor = colors.background;
    _activityIndicator.activityIndicatorViewStyle = PresentationTheme.current == PresentationTheme.brightTheme ? UIActivityIndicatorViewStyleGray : UIActivityIndicatorViewStyleWhiteLarge;
    self.loginToCloudStorageView.backgroundColor = colors.background;
    _progressView.progressLabel.textColor = colors.cellTextColor;
    if (!@available(iOS 26.0, *)) {
        _numberOfFilesLabel.textColor = colors.cellDetailTextColor;
        _toolbarContainer.backgroundColor = colors.background;
        _progressViewSeperator.backgroundColor = colors.separatorColor;
    }
}

- (void)updateForSizing
{
    self.tableView.rowHeight = [VLCCloudStorageTableViewCell heightOfCell];
    [self.tableView reloadData];
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return PresentationTheme.current.colors.statusBarStyle;
}

-(void)handleRefresh
{
    //set the title while refreshing
    _refreshControl.attributedTitle = [[NSAttributedString alloc] initWithString:NSLocalizedString(@"LOCAL_SERVER_REFRESH",nil)];
    //set the date and time of refreshing
    NSDateFormatter *formattedDate = [[NSDateFormatter alloc]init];
    [formattedDate setDateStyle:NSDateFormatterMediumStyle];
    [formattedDate setTimeStyle:NSDateFormatterShortStyle];
    NSString *lastupdated = [NSString stringWithFormat:NSLocalizedString(@"LOCAL_SERVER_LAST_UPDATE",nil),[formattedDate stringFromDate:[NSDate date]]];
    NSDictionary *attrsDictionary = [NSDictionary dictionaryWithObject:PresentationTheme.current.colors.cellDetailTextColor forKey:NSForegroundColorAttributeName];
    _refreshControl.attributedTitle = [[NSAttributedString alloc] initWithString:lastupdated attributes:attrsDictionary];

    [self requestInformationForCurrentPath];
}

- (void)requestInformationForCurrentPath
{
    [_activityIndicator startAnimating];
    [self.controller requestDirectoryListingAtPath:self.currentPath];
}

- (void)mediaListUpdated
{
    [_activityIndicator stopAnimating];
    [_refreshControl endRefreshing];

    [self.tableView reloadData];

    [self updateToolbarWithProgress:nil];
    NSUInteger count = self.controller.currentListFiles.count;
    NSString *title;
    if (count == 0)
        title = NSLocalizedString(@"NO_FILES", nil);
    else if (count != 1)
        title = [NSString stringWithFormat:NSLocalizedString(@"NUM_OF_FILES", nil), count];
    else
        title = NSLocalizedString(@"ONE_FILE", nil);
    
    if (@available(iOS 26.0, *)) {
        self.navigationItem.subtitle = title;
    } else {
        _numberOfFilesLabel.text = title;
    }
}

- (void)updateToolbarWithProgress:(NSNumber *)progress {
    if (progress != nil) {
        _progressView.progressBar.progress = progress.floatValue;
        [self updateToolbarWithStyle:VLCToolbarStyleProgress];
    } else if (!self.controller.isAuthorized) {
        [self updateToolbarWithStyle:VLCToolbarStyleNone];
    } else {
        [self updateToolbarWithStyle:VLCToolbarStyleNumOfFiles];
    }
}

- (void)updateToolbarWithStyle:(VLCToolbarStyle)style {
    BOOL isAtTop = self.tableView.contentOffset.y == -self.tableView.adjustedContentInset.top;
    switch(style) {
        case VLCToolbarStyleNone:
            if (@available(iOS 26.0, *)) {
                self.navigationItem.subtitle = NULL;
                self.tableView.topEdgeEffect.style = UIScrollEdgeEffectStyle.automaticStyle;
            }
            [_toolbarContainer setHidden:YES];
            self.tableView.contentInset = UIEdgeInsetsZero;
            self.tableView.verticalScrollIndicatorInsets = UIEdgeInsetsZero;
            break;
        case VLCToolbarStyleProgress:
            [_toolbarContainer setHidden:NO];
            [_progressView setHidden:NO];
            [_numberOfFilesLabel setHidden:YES];
            if (@available(iOS 26.0, *)) {
                self.tableView.topEdgeEffect.style = UIScrollEdgeEffectStyle.hardStyle;
            }
            [self.view layoutIfNeeded];
            self.tableView.contentInset = UIEdgeInsetsMake(_toolbarContainer.bounds.size.height, 0.0, 0.0, 0.0);
            self.tableView.verticalScrollIndicatorInsets = UIEdgeInsetsMake(_toolbarContainer.bounds.size.height, 0.0, 0.0, 0.0);
            break;
        case VLCToolbarStyleNumOfFiles:
            if (@available(iOS 26.0, *)) {
                [_toolbarContainer setHidden:YES];
                self.tableView.topEdgeEffect.style = UIScrollEdgeEffectStyle.automaticStyle;
                self.tableView.contentInset = UIEdgeInsetsZero;
                self.tableView.verticalScrollIndicatorInsets = UIEdgeInsetsZero;
            } else {
                [_toolbarContainer setHidden:NO];
                [_progressView setHidden:YES];
                [_numberOfFilesLabel setHidden:NO];
                [self.view layoutIfNeeded];
                self.tableView.contentInset = UIEdgeInsetsMake(_toolbarContainer.bounds.size.height, 0.0, 0.0, 0.0);
                self.tableView.verticalScrollIndicatorInsets = UIEdgeInsetsMake(_toolbarContainer.bounds.size.height, 0.0, 0.0, 0.0);
            }
            break;
    }
    
    if (isAtTop && self.tableView.contentInset.top != 0) {
        self.tableView.contentOffset = CGPointMake(0, -self.tableView.adjustedContentInset.top);
    }
}

- (void)updateRemainingTime:(NSString *)time
{
    [_progressView updateTime:time];
}

- (void)currentProgressInformation:(CGFloat)progress
{
    [_progressView.progressBar setProgress:progress animated:YES];
}

- (void)operationWithProgressInformationStarted
{
    [self updateToolbarWithProgress:@(0)];
}

- (void)operationWithProgressInformationStopped
{
    [self updateToolbarWithProgress:nil];
}

#pragma mark - UITableViewDataSources

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return self.controller.currentListFiles.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    return [UITableViewCell new];
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
}

- (void)goBack
{
    if ([self.currentPath isEqualToString: _initialPath]) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    if (((![self.currentPath isEqualToString:@""] && ![self.currentPath isEqualToString:@"/"]) && [self.currentPath length] > 0) && [self.controller isAuthorized]){
        self.currentPath = [self.currentPath stringByDeletingLastPathComponent];
        [self requestInformationForCurrentPath];
    } else {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

- (void)showLoginPanel
{
    self.loginToCloudStorageView.frame = self.tableView.frame;
    self.navigationItem.rightBarButtonItems = nil;
    self.tableView.refreshControl = nil;
    [self.tableView addSubview:self.loginToCloudStorageView];
}

- (void)updateViewAfterSessionChange
{
    if (_toolbarContainer.hidden || _progressView.hidden) {
        [self updateToolbarWithProgress:nil];
    }
    if (_authorizationInProgress || [self.controller isAuthorized]) {
        if (self.loginToCloudStorageView.superview) {
            [self.loginToCloudStorageView removeFromSuperview];
        }
    }
    if (![self.controller isAuthorized]) {
        [_activityIndicator stopAnimating];
        [self showLoginPanel];
        return;
    }

    self.tableView.refreshControl = _refreshControl;

    //  Set right bar buttons after cloud access is authorized
    NSMutableArray *barButtonItems = [[NSMutableArray alloc] initWithArray:@[
        _logoutButton
    ]];
    if (self.controller.supportSorting) {
        [barButtonItems addObject:_sortBarButtonItem];
    }
    if (self.controller.canPlayAll) {
        [barButtonItems addObject:[UIBarButtonItem themedPlayAllButtonWithTarget:self andSelector:@selector(playAllAction:)]];
    }
    self.navigationItem.rightBarButtonItems = barButtonItems;
    
    // Reload if we didn't come back from streaming
    if (self.currentPath == nil) {
        self.currentPath = @"";
    }

    if ([self.controller.currentListFiles count] == 0) {
        [self requestInformationForCurrentPath];
    }
}

- (void)logout
{
    _currentPath = nil;
    [self.controller logout];
    [self updateViewAfterSessionChange];
}

- (UIMenu *)sortMenu
{
    __weak typeof(self) weakSelf = self;
    UIDeferredMenuElement *actions = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *)) {
        completion([weakSelf sortActions] ?: @[]);
    }];
    return [UIMenu menuWithTitle:NSLocalizedString(@"SORT_BY", nil) children:@[actions]];
}

- (NSArray<UIMenuElement *> *)sortActions
{
    return @[
        [self sortActionForCriteria:VLCCloudSortingCriteriaName title:NSLocalizedString(@"NAME", nil)],
        [self sortActionForCriteria:VLCCloudSortingCriteriaModifiedDate title:NSLocalizedString(@"MODIFIED_DATE", nil)],
    ];
}

- (UIAction *)sortActionForCriteria:(VLCCloudSortingCriteria)criteria title:(NSString *)title
{
    __weak typeof(self) weakSelf = self;
    UIAction *action = [UIAction actionWithTitle:title
                                           image:nil
                                      identifier:nil
                                         handler:^(__kindof UIAction * _Nonnull action) {
        weakSelf.controller.sortBy = criteria;
        [weakSelf requestInformationForCurrentPath];
    }];
    action.state = self.controller.sortBy == criteria ? UIMenuElementStateOn : UIMenuElementStateOff;
    return action;
}

- (IBAction)loginAction:(id)sender
{
}

- (IBAction)playAllAction:(id)sender
{
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point
{
     VLCCloudStorageTableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];

    if (cell.isFavourable == false) {
        return nil;
    }
    
    UIContextMenuConfiguration *menuConfiguration = [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                                                            previewProvider:nil
                                                                                             actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
        NSMutableArray* actions = [[NSMutableArray alloc] init];

        NSString *optionTitle = cell.isFavourite ? NSLocalizedString(@"REMOVE_FAVORITE", "") : NSLocalizedString(@"ADD_FAVORITE", "");
        UIImage *image = cell.isFavourite ? [UIImage systemImageNamed:@"heart"] : [UIImage systemImageNamed:@"heart.fill"];

        [actions addObject:[UIAction actionWithTitle:optionTitle image:image identifier:nil handler:^(__kindof UIAction * _Nonnull action) {
            cell.isFavourite = !cell.isFavourite;
            [self triggerFavoriteForCell: cell];
        }]];

        UIMenu* menu = [UIMenu menuWithTitle:@"" children:actions];
        return menu;
    }];

    return menuConfiguration;
}

- (void)triggerFavoriteForCell:(VLCCloudStorageTableViewCell *)cell
{
  // nop
}

@end
