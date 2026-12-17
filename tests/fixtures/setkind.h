#ifndef MODC_MODULE_setkind_H
#define MODC_MODULE_setkind_H

#include <stdint.h>

typedef enum {
		NODE_FOR = 0,
		NODE_WHILE = 1,
		NODE_EXIT = 4
} NodeKind;

typedef uint64_t NodeKindSet;

static const NodeKindSet LOOP_KINDS = ((1ULL << NODE_FOR) | (1ULL << NODE_WHILE));

typedef struct SetBox {
	NodeKindSet kinds;
} SetBox;

void take(uint64_t s);
void setkind(void);

#endif /* MODC_MODULE_setkind_H */
