'use strict';
const { handleTranslate } = require('../_lib/core.cjs');
module.exports = (req, res) => handleTranslate(req, res);
module.exports.config = { maxDuration: 30 };
