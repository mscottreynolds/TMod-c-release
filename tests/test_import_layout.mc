program test_import_layout()

import
	printf,
	fprintf,
	stderr
from "stdio.h"

var
	x, 
	y: integer

begin
	printf("x = %d, y = %d\n", x, y)
	fprintf(stderr, "Just checking :)\n")
end
