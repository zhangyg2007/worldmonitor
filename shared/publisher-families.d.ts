export interface PublisherFamily {
  publisher: string;
  labels: string[];
}

export declare const PUBLISHER_FAMILIES: Readonly<Record<string, PublisherFamily>>;
export declare const MIN_CORROBORATING_PUBLISHERS: number;
/** Hosts each publisher family may serve links from (the curated domain table). */
export declare const PUBLISHER_FAMILY_DOMAIN_TABLE: Readonly<Record<string, readonly string[]>>;

export declare function publisherFamilyFor(label: unknown): string;
export declare function publisherFamiliesFor(labels: unknown): Set<string>;
export declare function countPublisherFamilies(labels: unknown): number;
export declare function publisherFamilyForItem(item: {
  source?: unknown;
  originPublisher?: unknown;
  originPublisherTrusted?: unknown;
}): string;
export declare function publisherNameForFamily(familyId: unknown): string;
