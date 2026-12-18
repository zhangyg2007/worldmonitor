-- =============================================================================
-- wm-pgvector 向量库初始化脚本（幂等，可重复执行）
-- 对象库: wm-pgvector / 库 wm / schema public（默认）
-- 职责: 存 "文本+向量+元数据"(RAG 检索面); 源数据留在源库 wm 库 wm schema
-- 实测结构: public.company_embeddings vector(1024), 3 索引
-- =============================================================================
CREATE EXTENSION IF NOT EXISTS vector;  -- pgvector, 默认 public schema

CREATE TABLE IF NOT EXISTS company_embeddings (
    id           bigint generated always as identity primary key,
    company      text not null,
    doc_type     text not null,              -- report | news
    ref_id       text,                       -- 源表 id (bg_reports.id / zh_news_events.id)
    title        text,
    summary      text,
    body         text,
    source       text,
    published_at timestamptz,
    model        text,
    dim          integer default 0,
    embedding    vector(1024),               -- bge-m3 输出固定 1024 维
    created_at   timestamptz default now()
);

-- 同 company/doc_type/ref_id 重灌先删(zh-collector 应用层 delete-then-insert 保证幂等)
CREATE UNIQUE INDEX IF NOT EXISTS company_embeddings_ref_uniq
    ON company_embeddings(company, doc_type, ref_id);
CREATE INDEX IF NOT EXISTS company_embeddings_company_doc
    ON company_embeddings(company, doc_type);
CREATE INDEX IF NOT EXISTS company_embeddings_hnsw
    ON company_embeddings
    USING hnsw (embedding vector_cosine_ops);