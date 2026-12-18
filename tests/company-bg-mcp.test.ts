import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import {
  sliceByScope,
  COMPANY_BG_REPORT_TOOL,
  COMPANY_BG_LIST_TOOL,
} from '../api/mcp/registry/company-bg-tools';

describe('company-bg-tools unit', () => {
  it('sliceByScope full keeps everything', () => {
    const md = '## X\n### 1. 身份与治理\nabc\n### 2. 行情\nxyz';
    const r = sliceByScope(md, 'full');
    assert.equal(r.truncated, false);
    assert.equal(r.md, md);
  });

  it('sliceByScope quotes keeps only quote/valuation sections', () => {
    const md = [
      '## Report',
      '### 1. 身份与治理',
      'abc',
      '### 2. 行情与估值',
      'close=100',
      '### 3. 财务',
      'revenue=1b',
      '### 4. 舆情',
      'news stuff',
    ].join('\n');
    const r = sliceByScope(md, 'quotes');
    assert.match(r.md, /行情与估值/);
    assert.match(r.md, /close=100/);
    assert.match(r.md, /财务/);
    assert.doesNotMatch(r.md, /身份与治理/);
    assert.doesNotMatch(r.md, /舆情/);
  });

  it('sliceByScope summary returns headings + first paragraph', () => {
    const md = [
      '# 贵州茅台 背调报告',
      '本报告基于东方财富与三源中文快讯生成。',
      '### 1. 身份与治理',
      '细节A',
      '### 2. 行情',
      '细节B',
    ].join('\n');
    const r = sliceByScope(md, 'summary');
    assert.match(r.md, /贵州茅台 背调报告/);
    assert.match(r.md, /本报告基于东方财富/);
    assert.match(r.md, /### 1. 身份与治理/);
    assert.doesNotMatch(r.md, /细节A/);
  });

  it('report tool schema & free tier', () => {
    assert.equal(COMPANY_BG_REPORT_TOOL.name, 'company_bg_report');
    assert.equal(COMPANY_BG_REPORT_TOOL._freeTier, true);
    assert.ok(
      (COMPANY_BG_REPORT_TOOL.inputSchema.required ?? []).length === 1,
      'required should be exactly one field',
    );
    assert.ok((COMPANY_BG_REPORT_TOOL.inputSchema.required as string[]).includes('company'));
    assert.ok(COMPANY_BG_REPORT_TOOL.inputSchema.properties.scope.enum.includes('full'));
    assert.ok(COMPANY_BG_REPORT_TOOL.inputSchema.properties.scope.enum.includes('summary'));
  });

  it('list tool schema & free tier', () => {
    assert.equal(COMPANY_BG_LIST_TOOL.name, 'company_bg_list');
    assert.equal(COMPANY_BG_LIST_TOOL._freeTier, true);
    assert.ok(COMPANY_BG_LIST_TOOL.inputSchema.properties.limit.maximum <= 100);
  });

  it('report tool rejects empty company (no fetch needed)', async () => {
    const res = await COMPANY_BG_REPORT_TOOL._execute!({ company: '   ' }, 'http://unused', { kind: 'free' });
    assert.equal(res.error, 'company_required');
  });

  it('report tool surfaces upstream failure as envelope (fetch stubbed)', async () => {
    const realFetch = globalThis.fetch;
    globalThis.fetch = (async () => {
      throw new Error('ENOTFOUND');
    }) as any;
    try {
      const res = await COMPANY_BG_REPORT_TOOL._execute!(
        { company: '贵州茅台' },
        'http://unused',
        { kind: 'free' },
      );
      assert.equal(res.error, 'zh_collector_unreachable');
      assert.match(String((res as any).detail ?? ''), /ENOTFOUND/);
    } finally {
      globalThis.fetch = realFetch;
    }
  });
});
