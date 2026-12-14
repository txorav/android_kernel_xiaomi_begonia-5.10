// SPDX-License-Identifier: GPL-2.0
/*
 * Empty "schedtune" cgroup controller so Android userspace written for
 * older kernels (cgroups.json lists schedtune) can mount it.
 * boost and prefer_idle accept writes and do nothing.
 */
#include <linux/cgroup.h>
#include <linux/slab.h>

static struct cgroup_subsys_state *schedtune_css_alloc(struct cgroup_subsys_state *parent)
{
	struct cgroup_subsys_state *css = kzalloc(sizeof(*css), GFP_KERNEL);

	return css ? css : ERR_PTR(-ENOMEM);
}

static void schedtune_css_free(struct cgroup_subsys_state *css)
{
	kfree(css);
}

static u64 schedtune_read(struct cgroup_subsys_state *css, struct cftype *cft)
{
	return 0;
}

static int schedtune_write(struct cgroup_subsys_state *css, struct cftype *cft, u64 val)
{
	return 0;
}

static struct cftype schedtune_files[] = {
	{ .name = "boost", .read_u64 = schedtune_read, .write_u64 = schedtune_write },
	{ .name = "prefer_idle", .read_u64 = schedtune_read, .write_u64 = schedtune_write },
	{ }
};

struct cgroup_subsys schedtune_cgrp_subsys = {
	.css_alloc = schedtune_css_alloc,
	.css_free = schedtune_css_free,
	.legacy_cftypes = schedtune_files,
};
