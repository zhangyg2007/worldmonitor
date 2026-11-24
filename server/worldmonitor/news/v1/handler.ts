import type { NewsServiceHandler } from '../../../../src/generated/server/worldmonitor/news/v1/service_server';

import { summarizeArticle } from './summarize-article';
import { getSummarizeArticleCache } from './get-summarize-article-cache';
import { listFeedDigest } from './list-feed-digest';
// Trust surface (#9093): the corroboration-label change log and the reader
// error-report queue. Upstream registers these in the same handler object.
import { listLabelChanges } from './list-label-changes';
import { listErrorReports, reviewErrorReport, submitErrorReport } from './error-reports';

export const newsHandler: NewsServiceHandler = {
  summarizeArticle,
  getSummarizeArticleCache,
  listFeedDigest,
  listLabelChanges,
  submitErrorReport,
  listErrorReports,
  reviewErrorReport,
};
