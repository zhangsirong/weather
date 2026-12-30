#import "ZSREditController.h"
#import "ZSRPageView.h"
#import "ZSRArea.h"
#import "MyData.h"

@implementation ZSREditController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"城市管理";
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.frame = CGRectMake(0, 0, self.view.bounds.size.width, 64);
    [button setTitle:@"添加城市" forState:UIControlStateNormal];
    [button addTarget:self action:@selector(addCity) forControlEvents:UIControlEventTouchUpInside];
    self.tableView.tableFooterView = button;
    self.tableView.rowHeight = 66;
}

- (void)addCity {
    [self.delegate addCityAnimated:YES];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.dataSource.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"editCell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"editCell"];
    ZSRPageView *page = self.dataSource[path.row];
    cell.accessibilityIdentifier = page.area.areaid;
    UIListContentConfiguration *content = [UIListContentConfiguration valueCellConfiguration];
    content.text = [page.area.namecn isEqual:page.area.description] ? page.area.namecn :
        [NSString stringWithFormat:@"%@  ·  %@", page.area.namecn,page.area.description];
    content.secondaryText = page.mydata ? [page.mydata.wendu stringByAppendingString:@"°"] : @"—";
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [self.delegate editControllerView:self didSelectRowAtIndexPath:path];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)path {
    return self.dataSource.count > 1;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    if (style == UITableViewCellEditingStyleDelete) {
        [self.delegate editControllerView:self deleteRowAtIndexPath:path];
        [self.tableView reloadData];
    }
}
@end
