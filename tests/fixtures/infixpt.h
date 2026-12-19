#ifndef MODC_MODULE_infixpt_H
#define MODC_MODULE_infixpt_H

typedef struct Point {
	integer x;
} Point;

static inline integer Point__add(Point self, Point other)
{
	return self.x + other.x;
}

static inline integer Point__mix(Point self, Point other)
{
	return self.x;
}

#endif /* MODC_MODULE_infix_H */
