/// Paths for the house-side screens.
abstract final class HousePaths {
  static String project(String id) => '/house/project/$id';
  static String members(String orgId) => '/house/$orgId/members';
  static const setup = '/house/setup';
  static const houses = '/house/list';
}
